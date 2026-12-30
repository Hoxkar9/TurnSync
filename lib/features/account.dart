import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../core/strings.dart';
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
            final message = context.tr(
              'Operación no disponible. Revisa los datos, permisos y conexión al servidor.',
              'Unavailable. Check your details, permissions and server connection.',
            );
            try {
              await widget.run();
            } catch (_) {
              if (context.mounted)
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(message)));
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
  String email = '', password = '', confirmation = '';
  @override
  Widget build(BuildContext context) {
    final activation = widget.activation;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (activation)
          Text(
            context.tr(
              'Debes sustituir la contraseña provisional. Usa al menos 12 caracteres y vuelve a entrar.',
              'Replace the temporary password with at least 12 characters and sign in again.',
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
                ? context.tr('Nueva contraseña', 'New password')
                : context.tr('Contraseña', 'Password'),
          ),
          onChanged: (v) => password = v,
        ),
        if (activation)
          TextField(
            obscureText: true,
            decoration: InputDecoration(
              labelText: context.tr('Repetir contraseña', 'Repeat password'),
            ),
            onChanged: (v) => confirmation = v,
          ),
        const SizedBox(height: 16),
        _Action(
          activation
              ? context.tr('Cambiar y salir', 'Change and sign out')
              : context.login,
          () async {
            if (activation) {
              if (password != confirmation ||
                  password.length < 12 ||
                  password.startsWith('TS!'))
                throw const FormatException();
              await _call('activate', {'password': password});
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
          _Action(
            context.tr('Recuperar contraseña', 'Reset password'),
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
              if (context.mounted)
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(message)));
            },
          ),
      ],
    );
  }
}

Widget _live<T>(Stream<T> stream, Widget Function(T) render) =>
    StreamBuilder<T>(
      stream: stream,
      builder: (context, state) {
        if (state.hasError)
          return Text(
            context.tr(
              'Acceso bloqueado o servicio sin configurar.',
              'Access blocked or service not configured.',
            ),
          );
        if (state.connectionState != ConnectionState.active || !state.hasData)
          return const LinearProgressIndicator();
        return render(state.data as T);
      },
    );
bool _confirmed(SnapshotMetadata m) => !m.isFromCache && !m.hasPendingWrites;
Widget _document(_Ref ref, Widget Function(_Doc) render) => _live(
  ref.snapshots(includeMetadataChanges: true),
  (d) => _confirmed(d.metadata) ? render(d) : const LinearProgressIndicator(),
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
                        .limit(50),
                    (d) => ListTile(
                      title: Text(key == 'team' ? d['name'] : d['action']),
                    ),
                  )
                else
                  Text(
                    context.tr(
                      'Permiso concedido. Los cuadrantes de prueba están en la demo local.',
                      'Permission granted. Test schedules are in the local demo.',
                    ),
                  ),
              ],
            ),
      ],
    );
    return member['role'] == ''
        ? details(null)
        : _document(
            org.collection('roles').doc(member['role']),
            (d) => details(d.data()),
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
        role?['permissions']?.contains(key) == true);
