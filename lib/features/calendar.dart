import 'package:flutter/material.dart';
import '../core/organization.dart';
import '../core/roster.dart';
import '../core/strings.dart';
import 'private_calendar.dart';

class CalendarPage extends StatefulWidget {
  final Membership member;
  final DateTime? initial;
  const CalendarPage(this.member, {super.key, this.initial});
  @override
  State<CalendarPage> createState() => _CalendarState();
}

class _CalendarState extends State<CalendarPage> {
  late DateTime focus = widget.initial ?? DateTime.now();
  bool week = false;
  Membership get member => widget.member;
  String label(Kind k) => context.tr(k.es, k.en);
  DateTime plus(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
  void move(int delta, {bool year = false}) {
    final target = DateTime(focus.year, focus.month + delta * (year ? 12 : 1));
    final last = DateTime(target.year, target.month + 1, 0).day;
    setState(
      () => focus = week && !year
          ? plus(focus, 7 * delta)
          : DateTime(target.year, target.month, focus.day.clamp(1, last)),
    );
  }

  Widget mark(Kind k) => Container(
    decoration: BoxDecoration(
      color: Color(k.color),
      borderRadius: BorderRadius.circular(8),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    child: Text(k.code, style: const TextStyle(fontWeight: FontWeight.bold)),
  );

  void detail(DateTime d, Shift s) {
    final loc = MaterialLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              loc.formatFullDate(d),
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: mark(s.kind),
              title: Text(label(s.kind)),
              subtitle: Text(s.hours),
            ),
            if (Roster.instance.indicative(member, d))
              Text(
                context.tr(
                  'Turno anual orientativo',
                  'Provisional annual shift',
                ),
              ),
            if (s.overnight)
              Text(context.tr('Salida al día siguiente', 'Ends next day')),
            Text('${context.tr("Total", "Total")} · ${clock(s.minutes)} h'),
            Text('${context.tr("Centro", "Workplace")} · ${member.site.name}'),
            Text(
              '${context.tr("Observaciones", "Notes")} · ${s.note.isEmpty ? "—" : s.note}',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(loc.closeButtonLabel),
            ),
          ],
        ),
      ),
    );
  }

  Widget day(DateTime d) {
    final s = Roster.instance.mine(member, d);
    final today = DateUtils.isSameDay(d, DateTime.now());
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    return Semantics(
      label: loc.formatFullDate(d),
      button: true,
      child: InkWell(
        key: ValueKey(iso(d)),
        onTap: () => detail(d, s),
        child: Container(
          margin: const EdgeInsets.all(1),
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: today ? theme.colorScheme.secondary.withAlpha(55) : null,
            border: today
                ? Border.all(color: theme.colorScheme.secondary, width: 2)
                : null,
          ),
          child: week
              ? ListTile(
                  leading: mark(s.kind),
                  title: Text('${loc.formatShortDate(d)} · ${label(s.kind)}'),
                  subtitle: Text('${s.hours}  ·  ${clock(s.minutes)} h'),
                  trailing: const Icon(Icons.chevron_right),
                )
              : Column(
                  children: [
                    FittedBox(
                      child: Text(
                        '${d.day}',
                        style: TextStyle(
                          fontWeight: today ? FontWeight.w900 : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (Roster.instance.indicative(member, d))
                      const Icon(Icons.schedule, size: 13),
                    const SizedBox(height: 4),
                    Tooltip(
                      message: label(s.kind),
                      child: FittedBox(child: mark(s.kind)),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget panel(Widget body) => Card(
    child: Padding(padding: const EdgeInsets.all(12), child: body),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.tr;
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    final first = DateTime(focus.year, focus.month);
    final start = plus(focus, 1 - focus.weekday);
    final summary = Roster.instance.month(member, focus);
    final offset = first.weekday - 1;
    final stats = {
      t('Días trabajados', 'Worked days'): '${summary.worked}',
      t('Horas programadas', 'Scheduled hours'): '${clock(summary.minutes)} h',
      for (final k in [
        Kind.off,
        Kind.agreement,
        Kind.vacationOff,
        Kind.vacation,
        Kind.holiday,
        Kind.extra,
      ])
        label(k): '${summary.count(k)}',
    };
    Widget arrow(int n, bool year) => IconButton(
      tooltip: year
          ? (n < 0
                ? t('Año anterior', 'Previous year')
                : t('Año siguiente', 'Next year'))
          : (n < 0 ? t('Anterior', 'Previous') : t('Siguiente', 'Next')),
      onPressed: () => move(n, year: year),
      icon: Icon(
        year
            ? (n < 0
                  ? Icons.keyboard_double_arrow_left
                  : Icons.keyboard_double_arrow_right)
            : (n < 0 ? Icons.chevron_left : Icons.chevron_right),
      ),
    );
    final calendar = panel(
      Column(
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 4,
            children: [
              for (final w in [false, true])
                ChoiceChip(
                  showCheckmark: false,
                  label: Text(w ? t('Semana', 'Week') : t('Mes', 'Month')),
                  selected: w == week,
                  onSelected: (_) => setState(() => week = w),
                ),
              FilledButton(
                onPressed: () => setState(() => focus = DateTime.now()),
                child: Text(t('Hoy', 'Today')),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            week
                ? '${loc.formatShortDate(start)} — ${loc.formatShortDate(plus(start, 6))}'
                : loc.formatMonthYear(focus),
            style: theme.textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              arrow(-1, true),
              arrow(-1, false),
              arrow(1, false),
              arrow(1, true),
            ],
          ),
          if (week)
            for (int i = 0; i < 7; i++) day(plus(start, i))
          else
            Table(
              children: [
                TableRow(
                  children: [
                    for (int i = 1; i <= 7; i++)
                      Center(child: Text(loc.narrowWeekdays[i % 7])),
                  ],
                ),
                for (int i = 0; i < summary.days.length + offset; i += 7)
                  TableRow(
                    children: [
                      for (int j = i; j < i + 7; j++)
                        if (j < offset || j >= summary.days.length + offset)
                          const SizedBox.shrink()
                        else
                          day(plus(first, j - offset)),
                    ],
                  ),
              ],
            ),
          const Divider(height: 28),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              for (final k in member.profile.shifts.keys)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    mark(k),
                    const SizedBox(width: 4),
                    Flexible(child: Text(label(k))),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
    final totals = panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t('Resumen mensual', 'Monthly summary'),
            style: theme.textTheme.titleLarge,
          ),
          Text(loc.formatMonthYear(focus)),
          for (final item in stats.entries)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Expanded(child: Text(item.key)),
                  Text(
                    item.value,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(context.label(Section.roster)),
        actions: [
          if (member.manager)
            IconButton(
              icon: const Icon(Icons.picture_as_pdf_outlined),
              tooltip: t('Consultar PDF privado', 'Private PDF preview'),
              onPressed: () => openPrivate(context),
            ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(
                    '${member.company.name} · ${member.site.name} · ${member.worker}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.secondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (_, box) => box.maxWidth >= 820
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 2, child: calendar),
                              const SizedBox(width: 16),
                              Expanded(child: totals),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              calendar,
                              const SizedBox(height: 16),
                              totals,
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
