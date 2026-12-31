import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../core/strings.dart';
import 'private_calendar.dart';
part 'management.dart';

typedef _Data = Map<String, dynamic>;
typedef _Ref = DocumentReference<_Data>;
typedef _Doc = DocumentSnapshot<_Data>;
FirebaseAuth get _auth => FirebaseAuth.instance;
FirebaseFirestore get _db => FirebaseFirestore.instance;
Future<dynamic> _call(String name, _Data data) async =>
    (await FirebaseFunctions.instanceFor(
      region: 'europe-southwest1',
    ).httpsCallable(name).call(data)).data;

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: _auth.userChanges(),
    builder: (context, state) {
      final user = state.data;
      return Scaffold(
        appBar: AppBar(
          title: Text(context.tr('Mi cuenta', 'My account')),
          actions: [
            if (user != null)
              IconButton(
                tooltip: context.tr('Cerrar sesión', 'Sign out'),
                onPressed: _auth.signOut,
                icon: const Icon(Icons.logout),
              ),
          ],
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                key: ValueKey(user?.uid),
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: user == null
                          ? const _Credentials()
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  user.email ?? '',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                if (!user.emailVerified) ...[
                                  Text(
                                    context.tr(
                                      'Verifica tu correo y vuelve aquí.',
                                      'Verify your email and return here.',
                                    ),
                                  ),
                                  _Action(
                                    context.tr(
                                      'Enviar verificación',
                                      'Send verification',
                                    ),
                                    () => user.sendEmailVerification(),
                                  ),
                                  _Action(
                                    context.tr(
                                      'Ya lo he verificado',
                                      'I verified it',
                                    ),
                                    () async {
                                      await user.reload();
                                      await _auth.currentUser?.getIdToken(true);
                                    },
                                  ),
                                ] else
                                  _document(
                                    _db.doc('pending/${user.uid}'),
                                    (pending) => pending.exists
                                        ? const _Credentials(activation: true)
                                        : _Home(user.uid),
                                  ),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _Action extends StatefulWidget {
  const _Action(this.title, this.run);
  final String title;
  final Future<void> Function() run;
  @override
  State<_Action> createState() => _ActionState();
}

class _ActionState extends State<_Action> {
  bool busy = false;
  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy
        ? null
        : () async {
            setState(() => busy = true);

            try {
              await widget.run();
            } catch (error) {
              if (context.mounted) {
                final message = accountError(
                  context,
                  error is FirebaseException ? error.code : 'unknown',
                );
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(message)));
              }
            } finally {
              if (mounted) setState(() => busy = false);
            }
          },
    child: Text(busy ? '…' : widget.title),
  );
}

class _Credentials extends StatefulWidget {
  const _Credentials({this.activation = false});
  final bool activation;
  @override
  State<_Credentials> createState() => _CredentialsState();
}

class _CredentialsState extends State<_Credentials> {
  String email = '', password = '';
  @override
  Widget build(BuildContext context) {
    final activation = widget.activation;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (activation)
          Text(
            context.tr(
              'Introduce la contraseña provisional de tu administrador para activar la cuenta. Después vuelve a entrar con tu contraseña personal.',
              'Enter the temporary password from your administrator to activate your account. Then sign in with your personal password.',
            ),
          )
        else
          TextField(
            key: const ValueKey('email'),
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: context.tr('Correo electrónico', 'Email'),
            ),
            onChanged: (v) => email = v.trim(),
          ),
        TextField(
          obscureText: true,
          decoration: InputDecoration(
            labelText: activation
                ? context.tr('Contraseña provisional', 'Temporary password')
                : context.tr('Contraseña', 'Password'),
          ),
          onChanged: (v) => password = v,
        ),
        const SizedBox(height: 16),
        _Action(
          activation
              ? context.tr('Activar y salir', 'Activate and sign out')
              : context.login,
          () async {
            if (activation) {
              await _call('activate', {'temporary': password.trim()});
              await _auth.signOut();
            } else {
              await _auth.signInWithEmailAndPassword(
                email: email,
                password: password,
              );
            }
          },
        ),
        if (!activation)
          Text(
            context.tr(
              'Primera vez con invitación personalizada de 24 h: indica el correo y pulsa el botón inferior. Crea tu contraseña desde el enlace e inicia sesión. Después se pedirá la provisional.',
              'First time with a 24 h invitation: enter your email and press the button below. Set a password from the email link and sign in. The temporary password is requested afterwards.',
            ),
          ),
        if (!activation)
          _Action(
            context.tr(
              'Primer acceso o recuperar contraseña',
              'First login or reset password',
            ),
            () async {
              final message = context.tr(
                'Si existe la cuenta, revisa tu correo.',
                'If the account exists, check your inbox.',
              );
              try {
                await _auth.sendPasswordResetEmail(email: email);
              } on FirebaseAuthException catch (e) {
                if (e.code != 'user-not-found') rethrow;
              }
              if (context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(message)));
              }
            },
          ),
      ],
    );
  }
}

Widget _live<T>(
  Stream<T> stream,
  Widget Function(T) render, {
  Widget Function()? onDenied,
}) => StreamBuilder<T>(
  stream: stream,
  builder: (context, state) {
    if (state.hasError) {
      final error = state.error;
      if (onDenied != null &&
          error is FirebaseException &&
          error.code == 'permission-denied') {
        return onDenied();
      }
      return Text(
        context.tr(
          'Acceso bloqueado o servicio sin configurar.',
          'Access blocked or service not configured.',
        ),
      );
    }
    if (state.connectionState != ConnectionState.active || !state.hasData) {
      return const LinearProgressIndicator();
    }
    return render(state.data as T);
  },
);
bool _confirmed(SnapshotMetadata m) => !m.isFromCache && !m.hasPendingWrites;
Widget _document(
  _Ref ref,
  Widget Function(_Doc) render, {
  Widget Function()? onDenied,
}) => _live(
  ref.snapshots(includeMetadataChanges: true),
  (d) => _confirmed(d.metadata) ? render(d) : const LinearProgressIndicator(),
  onDenied: onDenied,
);
Widget _list(
  Query<_Data> query,
  Widget Function(_Doc) item, {
  String empty = '',
}) => _live(
  query.snapshots(includeMetadataChanges: true),
  (s) => !_confirmed(s.metadata)
      ? const LinearProgressIndicator()
      : s.docs.isEmpty
      ? Text(empty)
      : Column(
          children: [
            for (final d in s.docs)
              KeyedSubtree(key: ValueKey(d.reference.path), child: item(d)),
          ],
        ),
);

class _Home extends StatelessWidget {
  const _Home(this.uid);
  final String uid;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _document(
        _db.doc('owners/$uid'),
        (owner) => owner.data()?['active'] == true
            ? const _Developer()
            : const SizedBox.shrink(),
      ),
      const Divider(),
      Text(
        context.tr('Mis empresas', 'My companies'),
        style: Theme.of(context).textTheme.titleLarge,
      ),
      _list(
        _db.collection('users/$uid/access'),
        (link) {
          final org = _db.collection('companies').doc(link.id);
          return ExpansionTile(
            title: Text(link['name']),
            children: [
              _document(
                org.collection('members').doc(uid),
                (m) => m.data()?['active'] != true
                    ? Text(context.tr('Cuenta suspendida', 'Account suspended'))
                    : _document(
                        org,
                        (_) => m['admin'] ? _Administration(org) : _Worker(m),
                      ),
              ),
            ],
          );
        },
        empty: context.tr('Sin empresas asignadas', 'No assigned companies'),
      ),
    ],
  );
}

class _Worker extends StatelessWidget {
  const _Worker(this.member);
  final _Doc member;
  @override
  Widget build(BuildContext context) {
    final org = member.reference.parent.parent!;
    Widget details(_Data? role) => Column(
      children: [
        ListTile(
          title: Text(member['name']),
          subtitle: Text(
            "${member['site']} · ${member['category']} · ${role?['name'] ?? '—'}",
          ),
        ),
        for (final key in _rights.keys)
          if (effectiveRight(key, member.data()!, role))
            ExpansionTile(
              title: Text(_label(context, key)),
              children: [
                if (key == 'team' || key == 'audit')
                  _list(
                    org
                        .collection(key == 'team' ? 'directory' : 'audit')
                        .where('site', isEqualTo: member['site'])
                        .limit(50),
                    (d) => ListTile(
                      title: Text(key == 'team' ? d['name'] : d['action']),
                    ),
                  )
                else if (key == 'import')
                  _privatePreview(context)
                else
                  _document(org.collection('rosters').doc(member.id), (
                    schedule,
                  ) {
                    final days = schedule.data()?['days'];
                    if (days is! Map || days.isEmpty) {
                      return Text(
                        context.tr(
                          'Sin jornadas publicadas',
                          'No shifts published',
                        ),
                      );
                    }
                    final dates = days.keys.whereType<String>().toList()
                      ..sort();
                    return Column(
                      children: [
                        for (final day in dates)
                          ListTile(
                            title: Text(day),
                            subtitle: Text(days[day].toString()),
                          ),
                      ],
                    );
                  }),
              ],
            ),
      ],
    );
    return member['role'] == ''
        ? details(null)
        : _document(
            org.collection('roles').doc(member['role']),
            (d) => details(d.data()),
            // A role moved to a different site no longer contributes any rights.
            onDenied: () => details(null),
          );
  }
}

bool effectiveRight(
  String key,
  Map<String, dynamic> member,
  Map<String, dynamic>? role,
) =>
    _rights.containsKey(key) &&
    member['active'] == true &&
    member['activation'] == false &&
    !member['deny'].contains(key) &&
    (member['allow'].contains(key) ||
        ((role?['site'] == null ||
                role?['site'] == '' ||
                role?['site'] == member['site']) &&
            role?['permissions']?.contains(key) == true));

Widget _privatePreview(BuildContext context) => TextButton.icon(
  onPressed: () => openPrivate(context),
  icon: const Icon(Icons.picture_as_pdf_outlined),
  label: Text(
    context.tr(
      'Vista privada de PDF · sin publicar',
      'Private PDF preview · no publishing',
    ),
  ),
);

String accountError(BuildContext context, String code) => switch (code) {
  'invalid-email' || 'missing-email' => context.tr(
    'Escribe un correo válido.',
    'Enter a valid email address.',
  ),
  'invalid-credential' ||
  'wrong-password' ||
  'user-not-found' ||
  'user-disabled' ||
  'invalid-login-credentials' ||
  'missing-password' => context.tr(
    'Revisa el correo y la contraseña o usa la recuperación.',
    'Check your email and password or reset your password.',
  ),
  'too-many-requests' || 'resource-exhausted' => context.tr(
    'Demasiados intentos. Espera unos minutos.',
    'Too many attempts. Try again in a few minutes.',
  ),
  'network-request-failed' ||
  'unavailable' ||
  'deadline-exceeded' => context.tr(
    'Sin conexión al servicio. Comprueba tu red e inténtalo de nuevo.',
    'Service unreachable. Check your connection and try again.',
  ),
  'failed-precondition' => context.tr(
    'Comprueba el centro o la invitación. Si ha caducado, pide una nueva.',
    'Check the site or invitation. Request a new one if expired.',
  ),
  'unauthenticated' => context.tr(
    'Verifica el correo y vuelve a entrar.',
    'Verify your email and sign in again.',
  ),
  'permission-denied' => context.tr(
    'Tu cuenta no tiene permiso para esta operación.',
    'Your account lacks permission for this action.',
  ),
  'not-found' => context.tr(
    'El servidor de cuentas aún no está disponible.',
    'Account server is not available yet.',
  ),
  _ => context.tr(
    'No se pudo completar la operación. Revisa los datos.',
    'Could not complete the request. Check your details.',
  ),
};
