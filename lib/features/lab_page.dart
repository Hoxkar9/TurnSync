import 'exchange_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/lab.dart';
import '../core/strings.dart';
import 'private_calendar.dart';

class LabPage extends StatefulWidget {
  const LabPage({super.key});
  @override
  State<LabPage> createState() => _LabPageState();
}

class _LabPageState extends State<LabPage> {
  late final Future<Lab> loaded = SharedPreferences.getInstance().then(
    (p) => Lab(p),
  );
  late Lab lab;
  bool busy = false;
  String t(String es, String en) => context.tr(es, en);
  String get password =>
      t('Contraseña ficticia (mín. 8)', 'Test password (min. 8)');
  String get alias => t('Alias ficticio', 'Test alias');
  String get temporary => t('Contraseña provisional', 'Temporary password');
  String get login => t('Entrar con perfil', 'Sign in as profile');
  String get activationLabel => t('Activar invitación', 'Activate invitation');
  String get start =>
      t('Crear administrador inicial', 'Create first administrator');
  String label(String key) => switch (key) {
    'swap' => t('Solicitar cambios', 'Request swaps'),
    'validate' => t('Validar cambios del centro', 'Review site swaps'),
    'team' => t('Directorio', 'Directory'),
    'roster' => t('Mi cuadrante', 'My schedule'),
    'import' => t('Vista privada de PDF', 'Private PDF preview'),
    'audit' => t('Registro de actividad', 'Activity log'),
    'orgs' => t('Empresa', 'Company'),
    'sites' => t('Centro', 'Site'),
    'roles' => t('Rango', 'Role'),
    'invite' => t('Invitación', 'Invitation'),
    'cancel' => t('Invitación anulada', 'Invitation canceled'),
    'assign' => t('Cambio de rango', 'Role changed'),
    'start' => start,
    'activate' => activationLabel,
    'enable' => t('Activación', 'Enabled'),
    'disable' => t('Desactivación', 'Disabled'),
    _ => key,
  };
  String error(Object e) => switch (e is StateError ? e.message : '') {
    'alias' => t(
      'Usa de 3 a 24 letras sin tildes, números o . _ -. Empieza con letra.',
      'Use 3–24 letters, numbers or . _ -. Start with a letter.',
    ),
    'name' => t(
      'Indica un nombre ficticio de hasta 50 caracteres.',
      'Enter a test name up to 50 characters.',
    ),
    'duplicate' => t(
      'Ese alias o nombre ya existe.',
      'That alias or name already exists.',
    ),
    'password' => t(
      'Usa 8–100 caracteres y evita el prefijo TS-.',
      'Use 8–100 characters without the TS- prefix.',
    ),
    'login' => t(
      'Revisa el alias y la contraseña. Si tienes una invitación, actívala primero.',
      'Check your alias and password. Activate pending invitations first.',
    ),
    'disabled' => t(
      'El perfil o la empresa están desactivados.',
      'Profile or company disabled.',
    ),
    'invite' => t(
      'Invitación incorrecta, usada o caducada. Solicita otra.',
      'Invalid, used or expired invitation. Request a new one.',
    ),
    _ => t(
      'Acción no disponible. Revisa los permisos y los datos.',
      'Unavailable. Check your permissions and input.',
    ),
  };
  void notice(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await task();
    } catch (e) {
      if (mounted) notice(error(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget button(String text, IconData icon, Future<void> Function() action) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: FilledButton.icon(
          onPressed: busy ? null : () => run(action),
          icon: Icon(icon),
          label: Text(text, textAlign: TextAlign.center),
        ),
      );
  Future<bool> form(
    String title,
    List<String> fields,
    Future<void> Function(List<String>) save, {
    String? hint,
    String initial = '',
    Set<String>? rights,
  }) async {
    final values = List.filled(fields.length, '');
    if (values.isNotEmpty) values[0] = initial;
    String? warning;
    bool saving = false;
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, refresh) => PopScope(
              canPop: !saving,
              child: AlertDialog(
                title: Text(title),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (hint != null) Text(hint),
                      for (var i = 0; i < fields.length; i++)
                        TextFormField(
                          initialValue: values[i],
                          enabled: !saving,
                          autocorrect: false,
                          enableSuggestions: false,
                          obscureText:
                              fields[i] == password || fields[i] == temporary,
                          decoration: InputDecoration(labelText: fields[i]),
                          onChanged: (v) => values[i] = v,
                        ),
                      if (rights != null)
                        for (final k in Lab.permissions)
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(label(k)),
                            value: rights.contains(k),
                            onChanged: saving
                                ? null
                                : (v) => refresh(() {
                                    if (v == true) {
                                      rights.add(k);
                                    } else {
                                      rights.remove(k);
                                    }
                                  }),
                          ),
                      if (warning != null)
                        Text(
                          warning!,
                          style: TextStyle(
                            color: Theme.of(ctx).colorScheme.error,
                          ),
                        ),
                      if (saving) const LinearProgressIndicator(),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: saving ? null : () => Navigator.pop(ctx, false),
                    child: Text(t('Cancelar', 'Cancel')),
                  ),
                  FilledButton(
                    onPressed: saving
                        ? null
                        : () async {
                            refresh(() => saving = true);
                            try {
                              await save(values);
                              if (ctx.mounted) Navigator.pop(ctx, true);
                            } catch (e) {
                              if (ctx.mounted) {
                                refresh(() {
                                  saving = false;
                                  warning = error(e);
                                });
                              }
                            }
                          },
                    child: Text(t('Confirmar', 'Confirm')),
                  ),
                ],
              ),
            ),
          ),
        ) ??
        false;
  }

  Future<RecordData?> pick(String title, List<RecordData> items) async {
    if (items.isEmpty) {
      notice(
        t(
          'Crea antes un rango en este centro.',
          'Create a role at this site first.',
        ),
      );
      return null;
    }
    return showDialog<RecordData>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title),
        children: [
          for (final r in items)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, r),
              child: Text(r['name']),
            ),
        ],
      ),
    );
  }

  Future<void> configure(
    String table, {
    RecordData? row,
    String? org,
    String? site,
  }) async {
    final rights = Set<String>.from(row?['rights'] ?? []);
    await form(
      '${row == null ? t("Crear", "Create") : t("Editar", "Edit")} · ${label(table)}',
      [t('Nombre ficticio', 'Test name')],
      (v) async {
        await lab.configure(
          table,
          v.first,
          id: row?['id'],
          org: org,
          site: site,
          rights: rights.toList(),
        );
      },
      initial: row?['name'] ?? '',
      hint: table == 'roles'
          ? t(
              'Para intercambiar activa Mi cuadrante y Solicitar cambios. La validación delegada se limita al centro.',
              'Enable My schedule and Request swaps to exchange. Delegated review is site-specific.',
            )
          : null,
      rights: table == 'roles' ? rights : null,
    );
  }

  Future<void> showInvite(String id, String code) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Invitación local', 'Local invitation')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$id@example.invalid'),
            SelectableText(code, style: Theme.of(ctx).textTheme.titleLarge),
            Text(
              t(
                'Válida 24 horas. Copia la provisional y cierra sesión. En «Activar invitación» usa el alias $id. No se envía correo.',
                'Valid 24 hours. Copy the code, sign out and activate using alias $id. No email is sent.',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('Cerrar', 'Close')),
          ),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(t('Copiar', 'Copy')),
          ),
        ],
      ),
    );
  }

  List<RecordData> roles(String site) =>
      lab.rows('roles').where((r) => r['site'] == site).toList();
  Future<void> invite(String org, [String? site]) async {
    String? role;
    if (site != null) {
      role = (await pick(
        t('Selecciona el rango', 'Choose a role'),
        roles(site),
      ))?['id'];
      if (role == null || !mounted) return;
    }
    late String code, id;
    if (await form(
      site == null
          ? t('Invitar administrador', 'Invite administrator')
          : t('Invitar trabajador', 'Invite worker'),
      [alias],
      (v) async {
        id = v.first.trim().toLowerCase();
        code = await lab.invite(
          id,
          org,
          site: site,
          role: role,
          manager: site == null,
        );
      },
      hint: t(
        'Solo alias ficticios y únicos, por ejemplo, luna01.',
        'Use unique test aliases only, such as luna01.',
      ),
    )) {
      await showInvite(id, code);
    }
  }

  Widget person(RecordData m) {
    final String id = m['id'];
    final pending = m['pending'] == true;
    final manager = m['admin'] == true;
    final role = manager
        ? t('Administrador de empresa', 'Company administrator')
        : roles(m['site']).firstWhere((r) => r['id'] == m['role'])['name'];
    final status = pending
        ? (m['expires'] == null
              ? t('Anulada', 'Canceled')
              : DateTime.now().millisecondsSinceEpoch >= m['expires']
              ? t('Caducada', 'Expired')
              : t('Pendiente', 'Pending'))
        : m['active']
        ? t('Activo', 'Active')
        : t('Inactivo', 'Disabled');
    return ExpansionTile(
      title: Text(id),
      subtitle: Text('$role · $status'),
      children: [
        if (pending)
          TextButton(
            onPressed: () => run(() async {
              final code = await lab.renew(id);
              await showInvite(id, code);
            }),
            child: Text(t('Renovar invitación', 'Renew invitation')),
          ),
        if (!pending || m['expires'] != null)
          TextButton(
            onPressed: () => run(() => lab.toggle(id)),
            child: Text(
              pending
                  ? t('Anular invitación', 'Cancel invitation')
                  : m['active']
                  ? t('Desactivar', 'Disable')
                  : t('Activar', 'Enable'),
            ),
          ),
        if (!manager)
          TextButton(
            onPressed: () => run(() async {
              final next = await pick(
                t('Cambiar rango', 'Change role'),
                roles(m['site']),
              );
              if (next != null) await lab.assign(id, next['id']);
            }),
            child: Text(t('Cambiar rango', 'Change role')),
          ),
      ],
    );
  }

  Widget sitePanel(RecordData s, List<RecordData> users) {
    final String id = s['id'], org = s['org'];
    return ExpansionTile(
      key: ValueKey(id),
      tilePadding: EdgeInsets.zero,
      title: Text(s['name']),
      subtitle: Text(label('sites')),
      children: [
        TextButton(
          onPressed: () => run(() => configure('sites', row: s, org: org)),
          child: Text(t('Editar centro', 'Edit site')),
        ),
        button(
          t('Crear rango', 'Create role'),
          Icons.badge_outlined,
          () => configure('roles', org: org, site: id),
        ),
        for (final r in roles(id))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(r['name']),
            subtitle: Text(
              (r['rights'] as List).cast<String>().map(label).join(' · '),
            ),
            trailing: const Icon(Icons.edit),
            onTap: () =>
                run(() => configure('roles', row: r, org: org, site: id)),
          ),
        button(
          t('Invitar trabajador', 'Invite worker'),
          Icons.person_add_alt,
          () => invite(org, id),
        ),
        for (final m in users.where((u) => u['site'] == id)) person(m),
      ],
    );
  }

  Widget history(String org) => ExpansionTile(
    title: Text(label('audit')),
    children: [
      for (final e
          in lab.rows('events').reversed.where((e) => e['org'] == org).take(50))
        ListTile(
          title: Text("${label(e['action'])} · ${e['name']}"),
          subtitle: Text(
            "${e['actor']} · ${e['at'].toString().substring(0, 16).replaceFirst('T', ' ')}",
          ),
        ),
    ],
  );
  Widget swaps(String org) =>
      button(t('Cambios de turno', 'Shift swaps'), Icons.swap_horiz, () async {
        await Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => ExchangePage(lab, org)),
        );
      });
  Widget organization(RecordData o) {
    final String id = o['id'];
    final users = lab.rows('users').where((u) => u['org'] == id).toList();
    return ExpansionTile(
      key: ValueKey(id),
      tilePadding: EdgeInsets.zero,
      title: Text(o['name']),
      subtitle: Text(
        o['active']
            ? label('orgs')
            : t('Empresa desactivada', 'Company disabled'),
      ),
      children: [
        if (lab.owner) ...[
          TextButton(
            onPressed: () => run(() => configure('orgs', row: o)),
            child: Text(t('Editar empresa', 'Edit company')),
          ),
          TextButton(
            onPressed: () => run(() => lab.toggle(id, company: true)),
            child: Text(
              o['active']
                  ? t('Desactivar empresa', 'Disable company')
                  : t('Activar empresa', 'Enable company'),
            ),
          ),
          if (o['active'])
            button(
              t('Invitar administrador', 'Invite administrator'),
              Icons.admin_panel_settings,
              () => invite(id),
            ),
          for (final m in users.where((u) => u['admin'] == true)) person(m),
        ],
        if (o['active']) ...[
          swaps(id),
          button(
            t('Crear centro', 'Create site'),
            Icons.add_business,
            () => configure('sites', org: id),
          ),
          for (final s in lab.rows('sites').where((x) => x['org'] == id))
            sitePanel(s, users),
        ],
        history(id),
      ],
    );
  }

  List<Widget> worker() {
    final org = lab.rows('orgs').single;
    return [
      Text(
        "${org['name']} · ${lab.rows('sites').single['name']} · ${lab.rows('roles').single['name']}",
        style: Theme.of(context).textTheme.titleMedium,
      ),
      if (lab.can('team'))
        ExpansionTile(
          title: Text(label('team')),
          children: [
            for (final m in lab.rows('users')) ListTile(title: Text(m['name'])),
          ],
        ),
      if (lab.can('audit')) history(org['id']),
      if (lab.can('import'))
        button(
          label('import'),
          Icons.picture_as_pdf,
          () => openPrivate(context),
        ),
      if (lab.can('roster') || lab.can('validate')) swaps(org['id']),
      if (!Lab.permissions.any(lab.can))
        Text(t('Sin permisos asignados', 'No permissions assigned')),
    ];
  }

  List<Widget> content() {
    final hint = t(
      'Usa un alias como luna01 y una contraseña inventada. No uses datos reales.',
      'Use a test alias such as luna01 and a made-up password. Never use real data.',
    );
    if (lab.empty) {
      return [
        Text(
          t(
            'Esta cuenta podrá gestionar todas las empresas de prueba de este móvil.',
            'This account will manage all test companies on this device.',
          ),
        ),
        button(start, Icons.admin_panel_settings, () async {
          await form(
            start,
            [alias, password],
            (v) => lab.start(v[0], v[1]),
            hint: hint,
          );
        }),
      ];
    }
    if (lab.session == null) {
      return [
        button(login, Icons.login, () async {
          await form(
            login,
            [alias, password],
            (v) => lab.login(v[0], v[1]),
            hint: hint,
          );
        }),
        button(activationLabel, Icons.mark_email_read_outlined, () async {
          if (await form(
                activationLabel,
                [alias, temporary, password],
                (v) => lab.activate(v[0], v[1], v[2]),
                hint: hint,
              ) &&
              mounted) {
            notice(
              t(
                'Invitación activada. Entra con tu contraseña personal.',
                'Activated. Sign in with your new password.',
              ),
            );
          }
        }),
      ];
    }
    return [
      Text(lab.session!, style: Theme.of(context).textTheme.headlineSmall),
      Text(
        lab.owner
            ? t('Administrador inicial', 'First administrator')
            : lab.admin
            ? t('Administrador de empresa', 'Company administrator')
            : t('Trabajador', 'Worker'),
      ),
      TextButton.icon(
        onPressed: () => setState(lab.exit),
        icon: const Icon(Icons.logout),
        label: Text(t('Cerrar sesión', 'Sign out')),
      ),
      if (lab.owner)
        button(
          t('Crear empresa', 'Create company'),
          Icons.add_business,
          () => configure('orgs'),
        ),
      if (lab.admin || lab.owner)
        for (final o in lab.rows('orgs')) organization(o)
      else
        ...worker(),
      if (lab.owner)
        TextButton(
          onPressed: () => run(() async {
            await form(
              t('¿Borrar solo el laboratorio?', 'Clear only the lab?'),
              [],
              (_) => lab.reset(),
              hint: t(
                'Se eliminarán los perfiles y empresas de prueba. Se conserva la demo.',
                'Test profiles and companies will be removed. The demo is preserved.',
              ),
            );
          }),
          child: Text(t('Restablecer laboratorio', 'Reset lab')),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Laboratorio local', 'Local lab'))),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FutureBuilder<Lab>(
                  future: loaded,
                  builder: (ctx, s) {
                    if (s.hasError) {
                      return Text(
                        t(
                          'No se pudieron leer los datos locales.',
                          'Could not read local data.',
                        ),
                      );
                    }
                    if (!s.hasData) return const LinearProgressIndicator();
                    lab = s.requireData;
                    return AbsorbPointer(
                      absorbing: busy,
                      child: Column(
                        key: ValueKey(lab.session),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.offline_bolt,
                                color: Theme.of(context).colorScheme.secondary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  t(
                                    'Sin conexión · Solo datos ficticios',
                                    'Offline · Test data only',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 28),
                          ...content(),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
