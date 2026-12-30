import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/private_schedule.dart';
import '../core/roster.dart';
import '../core/strings.dart';

Future<PrivateMonthly?> _read() async {
  final result = await const MethodChannel(
    'turnsync/documents',
  ).invokeMapMethod<dynamic, dynamic>('monthly');
  if (result == null) return null;
  final schedules = (result['monthly'] as List)
      .map((r) => List<String>.from(r))
      .toList();
  return PrivateMonthly(schedules, meta: result['meta'] as List? ?? const []);
}

Future<void> openPrivate(BuildContext context) async {
  try {
    final page = await _read();
    if (context.mounted && page != null) {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(builder: (_) => page),
      );
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Usa un PDF de texto mensual o anual en Android',
              'Use a monthly or annual text PDF on Android',
            ),
          ),
        ),
      );
    }
  }
}

class PrivateMonthly extends StatefulWidget {
  final List<List<String>> schedules;
  final List meta;
  const PrivateMonthly(this.schedules, {super.key, this.meta = const []});
  List<PdfRow> get records => [
    for (final (i, row) in schedules.indexed)
      PdfRow(row, i < meta.length ? meta[i] : {}),
  ];
  @override
  State<PrivateMonthly> createState() => _MonthlyState();
}

class _MonthlyState extends State<PrivateMonthly> {
  late final records = widget.records;
  late PdfRow selected = records.first;
  List<PdfRow> others = [];
  PdfRow? pair;
  String t(String es, String en) => context.tr(es, en);
  String alias(PdfRow r) =>
      '${t("Página", "Page")} ${r.data[0]} · ${t("Fila", "Row")} ${r.data[1]}';
  String scope(PdfRow r) => [
    r.site,
    if (r.category == 'C') t('Coordinadores', 'Coordinators'),
    if (r.category == 'D') t('Conductores', 'Drivers'),
  ].where((s) => s.isNotEmpty).join(' · ');
  String desc(PdfDay d) => [
    d.code,
    d.site,
    if (d.kind != null) t(d.kind!.es, d.kind!.en),
    if (d.shift?.start != null) d.shift!.hours,
    if (d.pending) t('Revisar', 'Review'),
  ].where((s) => s.isNotEmpty).join(' · ');

  Future<void> compare() async {
    try {
      final document = await _read();
      if (document == null || !mounted) return;
      final options = document.records.where(selected.matches).toList();
      if (options.isEmpty) throw const FormatException();
      setState(() {
        others = options;
        pair = null;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'Comprueba que los PDF sean anual y mensual del mismo periodo, terminal y categoría.',
                'Choose annual and monthly PDFs with matching period, terminal and category.',
              ),
            ),
          ),
        );
      }
    }
  }

  Future<void> reviewHours(PdfDay day) async {
    final start = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 8, minute: 0),
      helpText: t('Entrada', 'Start'),
    );
    if (!mounted || start == null) return;
    final end = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 15, minute: 0),
      helpText: t('Salida', 'End'),
    );
    if (!mounted || end == null) return;
    final a = start.hour * 60 + start.minute, b = end.hour * 60 + end.minute;
    if (a == b || (b - a) % 1440 > 960 || (day.kind == Kind.night) != (b < a)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t('Horario incompatible', 'Incompatible hours')),
        ),
      );
      return;
    }
    setState(
      () => selected.reviewed[day.code] = '${day.code}:${clock(a)}-${clock(b)}',
    );
  }

  void showDay(int i, PdfDay day, ComparedDay? diff) {
    final loc = MaterialLocalizations.of(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          loc.formatFullDate(DateTime(selected.year, selected.month, i + 1)),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(desc(day)),
              Text(day.site.isEmpty ? selected.site : day.site),
              if (day.shift?.start != null)
                Text('${clock(day.shift!.minutes)} h'),
              if (diff != null) ...[
                const Divider(),
                Text('${t("Anual", "Annual")} · ${desc(diff.annual)}'),
                Text('${t("Mensual", "Monthly")} · ${desc(diff.monthly)}'),
                if (diff.conflict)
                  Text(
                    t('Concesión anual protegida', 'Protected annual grant'),
                  ),
              ],
            ],
          ),
        ),
        actions: [
          if (diff == null && day.shift == null && day.kind != null)
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                reviewHours(day);
              },
              child: Text(
                t(
                  'Revisar horario de ${day.code} en esta fila y mes',
                  'Review ${day.code} hours for this row and month',
                ),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(loc.closeButtonLabel),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    final month = DateTime(selected.year, selected.month);
    final rows = records.where(
      (r) => r.month == selected.month && r.year == selected.year,
    );
    final source = selected.days, second = pair?.days;
    final changes = second == null
        ? <ComparedDay>[]
        : [
            for (int i = 0; i < source.length; i++)
              if (selected.annual)
                ComparedDay(source[i], second[i])
              else
                ComparedDay(second[i], source[i]),
          ];
    final days = changes.isEmpty
        ? source
        : changes.map((d) => d.effective).toList();
    final offset = month.weekday - 1;
    final summary = MonthSummary(
      days.map((d) => d.shift).whereType<Shift>().toList(),
    );
    final pending = days.where((d) => d.pending).length;
    final conflicts = changes.where((d) => d.conflict).length;
    final months =
        records.map((r) => DateTime(r.year, r.month)).toSet().toList()..sort();
    Widget tile(int i) {
      final d = days[i];
      final diff = changes.isEmpty ? null : changes[i];
      final issue = d.pending || diff?.conflict == true;
      final today = DateUtils.isSameDay(
        DateTime.now(),
        DateTime(month.year, month.month, i + 1),
      );
      return Padding(
        padding: const EdgeInsets.all(1),
        child: Material(
          color: d.kind == null
              ? theme.colorScheme.surfaceContainerHighest
              : Color(d.kind!.color).withAlpha(145),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(9),
            side: BorderSide(
              width: issue || today ? 2 : 1,
              color: issue
                  ? theme.colorScheme.error
                  : today
                  ? theme.colorScheme.secondary
                  : diff?.changed == true
                  ? theme.colorScheme.primary
                  : Colors.transparent,
            ),
          ),
          child: InkWell(
            onTap: () => showDay(i, d, diff),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  FittedBox(
                    child: Text(
                      '${i + 1}${issue
                          ? " !"
                          : diff?.changed == true
                          ? " •"
                          : ""}',
                    ),
                  ),
                  FittedBox(
                    child: Text(
                      d.code.isEmpty ? '—' : d.code,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  FittedBox(
                    child: Text(d.site, style: theme.textTheme.labelSmall),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t('Mi cuadrante · Privado', 'My schedule · Private')),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Card(
                child: Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(12),
                        children: [
                          Text(
                            selected.annual
                                ? t(
                                    'Anual · Turnos orientativos',
                                    'Annual · Provisional shifts',
                                  )
                                : t('Cuadrante mensual', 'Monthly schedule'),
                            style: theme.textTheme.titleLarge,
                          ),
                          Text(
                            t(
                              'Solo consulta · Sin nombres ni publicación',
                              'View only · No names or publication',
                            ),
                          ),
                          DropdownButton<DateTime>(
                            isExpanded: true,
                            value: month,
                            items: [
                              for (final m in months)
                                DropdownMenuItem(
                                  value: m,
                                  child: Text(loc.formatMonthYear(m)),
                                ),
                            ],
                            onChanged: (m) => setState(() {
                              selected = records.firstWhere(
                                (r) =>
                                    r.month == m!.month &&
                                    r.year == m.year &&
                                    r.data[1] == selected.data[1],
                                orElse: () => records.firstWhere(
                                  (r) =>
                                      r.month == m!.month && r.year == m.year,
                                ),
                              );
                              pair = null;
                              others = [];
                            }),
                          ),
                          DropdownButton<PdfRow>(
                            isExpanded: true,
                            value: selected,
                            items: [
                              for (final r in rows)
                                DropdownMenuItem(
                                  value: r,
                                  child: Text(
                                    '${alias(r)} · ${scope(r)}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) => setState(() {
                              selected = v!;
                              pair = null;
                              others = [];
                            }),
                          ),
                          Text(scope(selected)),
                          if (selected.restricted || pair?.restricted == true)
                            ColoredBox(
                              color: const Color(0xffffef9c),
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Text(
                                  t(
                                    'Condición especial. Revisa horarios y restricciones individuales.',
                                    'Special conditions. Check individual hours and restrictions.',
                                  ),
                                ),
                              ),
                            ),
                          OutlinedButton.icon(
                            onPressed: compare,
                            icon: const Icon(Icons.compare_arrows),
                            label: Text(
                              selected.annual
                                  ? t(
                                      'Comparar con PDF mensual',
                                      'Compare with monthly PDF',
                                    )
                                  : t(
                                      'Comparar con PDF anual',
                                      'Compare with annual PDF',
                                    ),
                            ),
                          ),
                          if (others.isNotEmpty) ...[
                            Text(
                              t(
                                'Selecciona la fila de la misma persona en el segundo PDF. El orden puede cambiar.',
                                'Select the same person in the second PDF. Row order may differ.',
                              ),
                            ),
                            DropdownButton<PdfRow>(
                              isExpanded: true,
                              value: pair,
                              hint: Text(
                                t('Fila para comparar', 'Row to compare'),
                              ),
                              items: [
                                for (final r in others)
                                  DropdownMenuItem(
                                    value: r,
                                    child: Text(alias(r)),
                                  ),
                              ],
                              onChanged: (r) => setState(() => pair = r),
                            ),
                          ],
                          if (changes.isNotEmpty) ...[
                            Text(
                              t(
                                'Resultado · Mensual con concesiones anuales protegidas',
                                'Result · Monthly with protected annual grants',
                              ),
                            ),
                            Text(
                              '• ${changes.where((d) => d.changed).length} ${t("cambios", "changes")} · ! $conflicts ${t("conflictos", "conflicts")}',
                            ),
                            TextButton(
                              onPressed: () => setState(() {
                                pair = null;
                                others = [];
                              }),
                              child: Text(
                                t('Cerrar comparación', 'Close comparison'),
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Table(
                            children: [
                              TableRow(
                                children: [
                                  for (int j = 1; j <= 7; j++)
                                    Center(
                                      child: Text(loc.narrowWeekdays[j % 7]),
                                    ),
                                ],
                              ),
                              for (int i = 0; i < offset + days.length; i += 7)
                                TableRow(
                                  children: [
                                    for (int j = i; j < i + 7; j++)
                                      if (j < offset ||
                                          j >= offset + days.length)
                                        const SizedBox.shrink()
                                      else
                                        tile(j - offset),
                                  ],
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            t('Resumen mensual', 'Monthly summary'),
                            style: theme.textTheme.titleLarge,
                          ),
                          Text(
                            '${summary.worked} ${t("días con horario", "timed days")} · ${clock(summary.minutes)} h',
                          ),
                          if (pending > 0)
                            Text(
                              t(
                                '$pending días por revisar. Total parcial.',
                                '$pending days to review. Partial total.',
                              ),
                            ),
                          for (final k in Kind.values)
                            if (days.any((d) => d.kind == k))
                              Row(
                                children: [
                                  Icon(
                                    Icons.circle,
                                    color: Color(k.color),
                                    size: 14,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(t(k.es, k.en))),
                                  Text(
                                    '${days.where((d) => d.kind == k).length}',
                                  ),
                                ],
                              ),
                          const Divider(),
                          for (final name in days.map(desc).toSet()) Text(name),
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
