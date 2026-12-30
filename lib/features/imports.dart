import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/importer.dart';
import '../core/organization.dart';
import '../core/roster.dart';
import '../core/strings.dart';

class ImportPage extends StatefulWidget {
  final Membership member;
  final List<Membership> scopes;
  const ImportPage(this.member, this.scopes, {super.key});
  @override
  State<ImportPage> createState() => _ImportState();
}

class _ImportState extends State<ImportPage> {
  late Membership member = widget.member;
  int year = DateTime.now().year, month = DateTime.now().month;
  bool busy = false, matrix = false;
  final store = Roster.instance;
  List<List<String>> source = [], rows = [];
  late Layout layout;
  String t(String es, String en) => context.tr(es, en);
  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> pick({bool privatePdf = false}) async {
    if (!member.manager) return;
    setState(() => busy = true);
    try {
      final result = await const MethodChannel(
        'turnsync/documents',
      ).invokeMethod<dynamic>(privatePdf ? 'monthly' : 'pick');
      if (!mounted || result == null) return;
      if (result is Map) {
        final schedules = (result['monthly'] as List)
            .map((r) => List<String>.from(r))
            .toList();
        await Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => PrivateMonthly(schedules)),
        );
        return;
      }
      if (privatePdf) throw const FormatException();
      final data = (result as List).map((r) => List<String>.from(r)).toList();
      if (data.isEmpty) throw const FormatException();
      setState(() {
        source = data;
        layout = Layout(source.first);
        matrix =
            layout.columns[Field.worker]! >= 0 &&
            layout.columns[Field.date]! < 0 &&
            layout.columns[Field.code]! < 0;
        rows = [];
      });
    } on MissingPluginException {
      message(
        t(
          'El lector de archivos requiere Android',
          'File reading requires Android',
        ),
      );
    } catch (_) {
      if (mounted) {
        message(
          privatePdf
              ? t(
                  'No se reconoce la tabla mensual PROG / REAL. Se necesita un PDF con texto.',
                  'Unrecognized PROG / REAL monthly table. A text PDF is required.',
                )
              : t(
                  'No se pudo leer el documento. Revisa formato y tamaño.',
                  'Cannot read document. Check format and size.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit(int index) async {
    final copy = [...rows[index]];
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Corregir fila', 'Edit row')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final f in Field.values)
                TextFormField(
                  initialValue: copy[f.index],
                  decoration: InputDecoration(labelText: t(f.es, f.en)),
                  onChanged: (v) => copy[f.index] = v.trim(),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('Cancelar', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Guardar', 'Save')),
          ),
        ],
      ),
    );
    if (save == true && mounted) setState(() => rows[index] = copy);
  }

  Future<void> publish(RosterPreview preview) async {
    final entries = preview.entries.values.toList();
    final count = entries.where((e) => store.exists(member, e)).length;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Confirmar publicación', 'Confirm publication')),
        content: Text(
          '${member.company.name} · ${member.site.name} · ${member.category.code}\n'
          '${entries.length} ${t("filas", "rows")} · $count ${t("reemplazos publicados", "published replacements")}\n'
          '${t("Solo se sustituirán los días indicados. Revisa antes el resultado del OCR.", "Only listed days will change. Check OCR results first.")}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('Cancelar', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Confirmar', 'Confirm')),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true) return;
    setState(() => busy = true);
    try {
      await store.publish(member, entries, confirmed: true);
      if (!mounted) return;
      setState(() {
        source = [];
        rows = [];
      });
      message(t('Publicado en este dispositivo', 'Published on this device'));
    } catch (_) {
      if (mounted) message(t('No se pudo publicar', 'Unable to publish'));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget mapping() {
    final width = source.fold<int>(0, (n, r) => n > r.length ? n : r.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t('Asignar columnas', 'Map columns'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(
          source.take(3).map((r) => r.join(' · ')).join('\n'),
          maxLines: 6,
          overflow: TextOverflow.ellipsis,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: matrix,
          title: Text(t('Fechas en columnas', 'Dates across columns')),
          onChanged: (v) => setState(() => matrix = v),
        ),
        if (!matrix)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: layout.header,
            title: Text(t('Primera fila de encabezado', 'Header row')),
            onChanged: (v) => setState(() => layout.header = v!),
          ),
        for (final f in Field.values)
          if (!matrix || f == Field.worker)
            DropdownButtonFormField<int>(
              key: ValueKey(f),
              value: layout.columns[f],
              isExpanded: true,
              decoration: InputDecoration(labelText: t(f.es, f.en)),
              items: [
                const DropdownMenuItem(value: -1, child: Text('—')),
                for (int i = 0; i < width; i++)
                  DropdownMenuItem(
                    value: i,
                    child: Text(
                      '${i + 1} · ${i < source.first.length ? source.first[i] : ""}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => layout.columns[f] = v!),
            ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () {
            if (matrix) {
              try {
                final expanded = layout.matrix(source);
                setState(() => rows = expanded);
              } on FormatException {
                message(
                  t(
                    'Comprueba ID y datos (máximo 5000 turnos)',
                    'Check ID and data (5000 shifts max)',
                  ),
                );
              }
              return;
            }
            final cols = layout.columns.values.where((c) => c >= 0);
            if (cols.toSet().length != cols.length ||
                [
                  Field.worker,
                  Field.date,
                  Field.code,
                ].any((f) => layout.columns[f]! < 0) ||
                (layout.columns[Field.start]! < 0) !=
                    (layout.columns[Field.end]! < 0) ||
                source.length <= (layout.header ? 1 : 0)) {
              message(
                t(
                  'Revisa ID, fecha, turno y columnas repetidas o incompletas',
                  'Check ID, date, shift and duplicated or incomplete columns',
                ),
              );
              return;
            }
            setState(
              () => rows = source
                  .skip(layout.header ? 1 : 0)
                  .map(layout.map)
                  .toList(),
            );
          },
          child: Text(t('Vista previa', 'Preview')),
        ),
      ],
    );
  }

  Widget preview() {
    final p = RosterPreview(
      member,
      layout,
      rows,
      year,
      month == 0 ? null : month,
      store: store,
    );
    final codes = rows
        .map((r) => r[2].trim().toUpperCase())
        .where((v) => v.isNotEmpty)
        .toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextButton(
          onPressed: () => setState(() => rows = []),
          child: Text(t('Reasignar columnas', 'Remap columns')),
        ),
        ExpansionTile(
          title: Text(t('Asignar códigos', 'Map codes')),
          children: [
            for (final code in codes.take(64))
              DropdownButtonFormField<Kind>(
                key: ValueKey(code),
                isExpanded: true,
                value: layout.resolve(code),
                decoration: InputDecoration(labelText: code),
                items: [
                  for (final k in member.profile.shifts.keys)
                    DropdownMenuItem(
                      value: k,
                      child: Text('${k.code} · ${t(k.es, k.en)}'),
                    ),
                ],
                onChanged: (v) => setState(() => layout.aliases[code] = v!),
              ),
          ],
        ),
        Text(
          '${t("Vista previa", "Preview")} · ${rows.length} · ${p.errors.length} ${t("errores", "errors")}',
        ),
        Text(
          t(
            'Pulsa una fila para corregirla. Comprueba los datos del OCR.',
            'Tap a row to edit it. Check OCR results.',
          ),
        ),
        SizedBox(
          height: 320,
          child: ListView.builder(
            itemCount: rows.length,
            itemBuilder: (ctx, i) {
              final e = p.entries[i], error = p.errors[i];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${i + 1}. ${rows[i].join(" · ")}'),
                subtitle: Text(
                  error != null
                      ? t(error.es, error.en)
                      : '${iso(e!.date)} · ${t(e.shift.kind.es, e.shift.kind.en)} · ${e.shift.hours}'
                            '${store.exists(member, e) ? t(" · Reemplazo", " · Replace") : ""}',
                ),
                leading: Icon(
                  error != null ? Icons.error_outline : Icons.edit_outlined,
                  color: error != null
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
                onTap: () => edit(i),
                trailing: IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  tooltip: t('Excluir fila', 'Exclude row'),
                  onPressed: () => setState(() => rows.removeAt(i)),
                ),
              );
            },
          ),
        ),
        FilledButton(
          onPressed: p.errors.isEmpty ? () => publish(p) : null,
          child: Text(t('Publicar', 'Publish')),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!member.manager) {
      return const Scaffold(body: Center(child: Icon(Icons.lock)));
    }
    final loc = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t('Importar cuadrantes', 'Import schedules'))),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: AbsorbPointer(
                    absorbing: busy,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          t(
                            'Empresa · Centro · Categoría',
                            'Company · Workplace · Category',
                          ),
                        ),
                        DropdownButton<Membership>(
                          value: member,
                          isExpanded: true,
                          items: [
                            for (final m in widget.scopes)
                              if (m.manager)
                                DropdownMenuItem(
                                  value: m,
                                  child: Text(
                                    '${m.company.name} · ${m.site.name} · ${m.category.code}',
                                  ),
                                ),
                          ],
                          onChanged: source.isNotEmpty
                              ? null
                              : (v) => setState(() => member = v!),
                        ),
                        Text('ID · ${member.profile.workers.join(", ")}'),
                        Row(
                          children: [
                            IconButton(
                              onPressed: year > 1900
                                  ? () => setState(() => year--)
                                  : null,
                              icon: const Icon(Icons.chevron_left),
                            ),
                            Text('$year'),
                            IconButton(
                              onPressed: year < 2200
                                  ? () => setState(() => year++)
                                  : null,
                              icon: const Icon(Icons.chevron_right),
                            ),
                            Expanded(
                              child: DropdownButton<int>(
                                value: month,
                                isExpanded: true,
                                items: [
                                  for (int i = 0; i <= 12; i++)
                                    DropdownMenuItem(
                                      value: i,
                                      child: Text(
                                        i == 0
                                            ? t('Anual', 'Annual')
                                            : loc.formatMonthYear(
                                                DateTime(year, i),
                                              ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: (v) => setState(() => month = v!),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          t(
                            'Solo archivos ficticios · Android · 12 MB',
                            'Fictional files only · Android · 12 MB',
                          ),
                        ),
                        const Text('PDF · XLSX · XLS · CSV · JPG · PNG'),
                        const SizedBox(height: 12),
                        if (busy) const LinearProgressIndicator(),
                        if (source.isEmpty) ...[
                          OutlinedButton.icon(
                            icon: const Icon(Icons.privacy_tip_outlined),
                            label: Text(
                              t('PDF mensual privado', 'Private monthly PDF'),
                            ),
                            onPressed: () => pick(privatePdf: true),
                          ),
                          Text(
                            t(
                              'PROG / REAL · Solo consulta, sin nombres ni publicación.',
                              'PROG / REAL · Read only, no names or publishing.',
                            ),
                          ),
                          const Divider(),
                        ],
                        if (source.isEmpty)
                          FilledButton.icon(
                            onPressed: () => pick(),
                            icon: const Icon(Icons.upload_file),
                            label: Text(t('Elegir archivo', 'Choose file')),
                          )
                        else ...[
                          TextButton(
                            onPressed: () => setState(() {
                              rows = [];
                              source = [];
                            }),
                            child: Text(
                              t('Descartar borrador', 'Discard draft'),
                            ),
                          ),
                          if (rows.isEmpty) mapping() else preview(),
                        ],
                        ExpansionTile(
                          title: Text(t('Historial', 'History')),
                          children: [
                            for (final event in store.history(member))
                              ListTile(
                                title: Text(
                                  '${event["actor"]} · ${event["dates"].length}',
                                ),
                                subtitle: Text(
                                  DateTime.parse(
                                    event['at'],
                                  ).toLocal().toString(),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PrivateMonthly extends StatefulWidget {
  final List<List<String>> schedules;
  const PrivateMonthly(this.schedules, {super.key});
  @override
  State<PrivateMonthly> createState() => _MonthlyState();
}

class _MonthlyState extends State<PrivateMonthly> {
  int selected = 0;
  @override
  Widget build(BuildContext context) {
    final t = context.tr;
    final row = widget.schedules[selected];
    final days = row.skip(4).toList();
    String alias(List<String> r) =>
        '${t("Página", "Page")} ${r[0]} · ${t("Fila", "Row")} ${r[1]}';
    return Scaffold(
      appBar: AppBar(title: Text(t('Vista privada', 'Private preview'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Card(
                child: Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          Text(
                            '${row[2]} / ${row[3]} · ${widget.schedules.length} ${t("filas", "rows")}',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(
                            t(
                              'Solo consulta. Elige la fila por su posición en el PDF. ? indica un valor sin reconocer.',
                              'Read only. Select the row by position in the PDF. ? means an unrecognized value.',
                            ),
                          ),
                          DropdownButton<int>(
                            value: selected,
                            isExpanded: true,
                            items: [
                              for (final (i, r) in widget.schedules.indexed)
                                DropdownMenuItem(
                                  value: i,
                                  child: Text(alias(r)),
                                ),
                            ],
                            onChanged: (v) => setState(() => selected = v!),
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final (i, cell) in days.indexed)
                                Container(
                                  width: 74,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    color:
                                        (cell.contains('?')
                                                ? Theme.of(
                                                    context,
                                                  ).colorScheme.secondary
                                                : Theme.of(
                                                    context,
                                                  ).colorScheme.primary)
                                            .withAlpha(30),
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        '${i + 1}',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.labelSmall,
                                      ),
                                      Text(
                                        cell.split(' ').first.isEmpty
                                            ? '—'
                                            : cell.split(' ').first,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleMedium,
                                      ),
                                      Text(cell.split(' ').skip(1).join(' ')),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: FilledButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(
                          t('Descartar vista previa', 'Discard preview'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
