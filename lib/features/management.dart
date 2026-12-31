part of 'account.dart';

const _rights = {
  'team': ('Directorio', 'Directory'),
  'roster': ('Mi cuadrante', 'My schedule'),
  'import': ('Importar cuadrantes', 'Import schedules'),
  'audit': ('Historial de altas', 'Account history'),
};
String _label(BuildContext context, String key) =>
    context.tr(_rights[key]!.$1, _rights[key]!.$2);

class _Developer extends StatelessWidget {
  const _Developer();
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        context.tr('Panel de desarrollador', 'Developer panel'),
        style: Theme.of(context).textTheme.titleLarge,
      ),
      _Action(
        context.tr('Crear empresa', 'Create company'),
        () => _form(context, {'name': context.tr('Empresa', 'Company')}, (
          data,
        ) async {
          await _manage({'action': 'create', ...data});
          return null;
        }),
      ),
      _list(
        _db.collection('companies'),
        (d) => ExpansionTile(
          title: Text(d['name']),
          children: [
            _toggle(context, d),
            if (d['active']) _newAccount(context, d.reference, true),
            _list(
              d.reference.collection('members').where('admin', isEqualTo: true),
              (m) => _toggle(context, m),
            ),
          ],
        ),
      ),
    ],
  );
}

Widget _toggle(BuildContext context, _Doc d) => d.data()?['activation'] == true
    ? ListTile(
        title: Text(d['name']),
        trailing: IconButton(
          icon: const Icon(Icons.block),
          tooltip: context.tr('Invalidar invitación', 'Invalidate invitation'),
          onPressed: () => _form(context, {}, (_) async {
            await _manage({
              'action': 'cancel',
              'company': d.reference.parent.parent!.id,
              'uid': d.id,
            });
            return null;
          }),
        ),
        subtitle: _Action(
          context.tr('Renovar invitación', 'Renew invitation'),
          () => _form(context, {}, (_) async {
            final result = await _call('renew', {
              'company': d.reference.parent.parent!.id,
              'uid': d.id,
            });
            return result['temporary'] as String;
          }),
        ),
      )
    : SwitchListTile(
        title: Text(d['name']),
        value: d['active'],
        onChanged: d.id == _auth.currentUser?.uid
            ? null
            : (v) async {
                try {
                  final org = d.reference.parent.parent;
                  await _manage({
                    'action': org == null ? 'company' : 'status',
                    'company': org?.id ?? d.id,
                    'uid': d.id,
                    'active': v,
                  });
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          context.tr('Cambio rechazado', 'Change rejected'),
                        ),
                      ),
                    );
                  }
                }
              },
      );

class _Administration extends StatelessWidget {
  const _Administration(this.org);
  final _Ref org;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        context.tr('Administración', 'Administration'),
        style: Theme.of(context).textTheme.titleLarge,
      ),
      _newAccount(context, org, false),
      _privatePreview(context),
      ExpansionTile(
        title: Text(
          context.tr('Registro administrativo', 'Administrative log'),
        ),
        children: [
          _list(
            org.collection('audit').orderBy('at', descending: true).limit(50),
            (entry) => ListTile(
              title: Text(entry['action']),
              subtitle: Text(
                "${(entry['at'] as Timestamp).toDate().toLocal()}\n${entry['actor']} → ${entry['target']}",
              ),
            ),
          ),
        ],
      ),
      TextButton.icon(
        icon: const Icon(Icons.add),
        label: Text(context.tr('Crear rango', 'Create role')),
        onPressed: () => _editRole(context, org),
      ),
      _list(
        org.collection('roles'),
        (r) => ListTile(
          title: Text(r['name']),
          trailing: const Icon(Icons.edit),
          onTap: () => _editRole(context, org, r),
        ),
      ),
      _list(
        org.collection('members').where('admin', isEqualTo: false),
        (m) => Column(
          children: [
            _toggle(context, m),
            if (!m["activation"])
              _Action(
                context.tr("Rango y permisos", "Role and permissions"),
                () => _assign(context, org, m),
              ),
          ],
        ),
      ),
    ],
  );
}

Widget _newAccount(BuildContext context, _Ref org, bool admin) => _Action(
  admin
      ? context.tr('Añadir administrador', 'Add administrator')
      : context.tr('Añadir trabajador', 'Add worker'),
  () => _form(
    context,
    {
      'email': context.tr('Correo electrónico', 'Email'),
      'name': context.tr('Nombre', 'Name'),
      'number': context.tr('Identificador', 'Employee ID'),
      'site': context.tr('Centro', 'Site'),
      'category': context.tr('Categoría', 'Category'),
    },
    (data) async {
      final result = await _call('provision', {
        ...data,
        'company': org.id,
        'admin': admin,
      });
      return result['temporary'] as String?;
    },
  ),
);

Future<void> _form(
  BuildContext context,
  Map<String, String> labels,
  Future<String?> Function(_Data) save,
) async {
  final data = <String, dynamic>{};
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (labels.isEmpty)
              Text(
                ctx.tr(
                  '¿Invalidar la contraseña provisional anterior?',
                  'Invalidate the previous temporary password?',
                ),
              ),
            for (final field in labels.entries)
              TextField(
                decoration: InputDecoration(labelText: field.value),
                onChanged: (v) => data[field.key] = v.trim(),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(ctx.tr('Cancelar', 'Cancel')),
        ),
        _Action(ctx.tr('Guardar', 'Save'), () async {
          if (labels.keys.any((k) => data[k] == null || data[k] == '')) {
            throw const FormatException();
          }
          final temporary = await save(data);
          if (!ctx.mounted) return;
          if (temporary != null) {
            await showDialog<void>(
              context: ctx,
              barrierDismissible: false,
              builder: (dialog) => AlertDialog(
                title: Text(
                  dialog.tr(
                    'Contraseña provisional · 24 h',
                    'Temporary password · 24 h',
                  ),
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      dialog.tr(
                        'Entrégala en privado. Solo se muestra una vez.',
                        'Share privately. Shown only once.',
                      ),
                    ),
                    SelectableText(temporary),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: Text(dialog.tr('Cerrar', 'Close')),
                  ),
                ],
              ),
            );
          }
          if (ctx.mounted) Navigator.pop(ctx);
        }),
      ],
    ),
  );
}

void _editRole(BuildContext context, _Ref org, [_Doc? role]) {
  var name = role?.data()?['name'] as String? ?? '';
  var site = role?.data()?['site'] as String? ?? '';
  final permissions = Set<String>.from(role?.data()?['permissions'] ?? []);
  _editor(
    context,
    (ctx, refresh) => [
      TextFormField(
        initialValue: name,
        onChanged: (v) => name = v.trim(),
        decoration: InputDecoration(
          labelText: ctx.tr('Nombre del rango', 'Role name'),
        ),
      ),
      TextFormField(
        initialValue: site,
        onChanged: (v) => site = v.trim(),
        decoration: InputDecoration(
          labelText: ctx.tr(
            'Centro (vacío para todos)',
            'Site (empty for all)',
          ),
        ),
      ),
      for (final k in _rights.keys)
        CheckboxListTile(
          title: Text(_label(ctx, k)),
          value: permissions.contains(k),
          onChanged: (v) => refresh(() {
            if (v == true) {
              permissions.add(k);
            } else {
              permissions.remove(k);
            }
          }),
        ),
    ],
    () => _manage({
      'action': 'role',
      'company': org.id,
      'site': site,
      'id': role?.id ?? org.collection('roles').doc().id,
      'name': name,
      'permissions': permissions.toList(),
    }),
  );
}

Future<void> _assign(BuildContext context, _Ref org, _Doc member) async {
  final roles = await org
      .collection('roles')
      .get(const GetOptions(source: Source.server));
  if (!context.mounted) return;
  String role = member['role'];
  final allow = Set<String>.from(member['allow']),
      deny = Set<String>.from(member['deny']);
  _editor(
    context,
    (ctx, refresh) => [
      DropdownButtonFormField<String>(
        value: role,
        isExpanded: true,
        items: [
          DropdownMenuItem(
            value: '',
            child: Text(ctx.tr('Sin rango', 'No role')),
          ),
          for (final r in roles.docs)
            DropdownMenuItem(value: r.id, child: Text(r['name'])),
        ],
        onChanged: (v) => refresh(() => role = v!),
      ),
      for (final k in _rights.keys)
        DropdownButtonFormField<int>(
          decoration: InputDecoration(labelText: _label(ctx, k)),
          value: deny.contains(k)
              ? -1
              : allow.contains(k)
              ? 1
              : 0,
          items: [
            DropdownMenuItem(
              value: 0,
              child: Text(ctx.tr('Heredar', 'Inherit')),
            ),
            DropdownMenuItem(
              value: 1,
              child: Text(ctx.tr('Permitir', 'Allow')),
            ),
            DropdownMenuItem(value: -1, child: Text(ctx.tr('Denegar', 'Deny'))),
          ],
          onChanged: (v) => refresh(() {
            allow.remove(k);
            deny.remove(k);
            if (v == 1) allow.add(k);
            if (v == -1) deny.add(k);
          }),
        ),
    ],
    () => _manage({
      'action': 'assign',
      'company': org.id,
      'uid': member.id,
      'role': role,
      'allow': allow.toList(),
      'deny': deny.toList(),
    }),
  );
}

void _editor(
  BuildContext context,
  List<Widget> Function(BuildContext, StateSetter) fields,
  Future<void> Function() save,
) {
  showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => AlertDialog(
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: fields(ctx, refresh),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.tr('Cancelar', 'Cancel')),
          ),
          _Action(ctx.tr('Guardar', 'Save'), () async {
            await save();
            if (ctx.mounted) Navigator.pop(ctx);
          }),
        ],
      ),
    ),
  );
}

Future<void> _manage(_Data data) async {
  await _call('manage', data);
}
