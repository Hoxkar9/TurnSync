import 'package:flutter/material.dart';
import '../core/exchange.dart';
import '../core/lab.dart';
import '../core/strings.dart';
import '../core/roster.dart' show Kind;

class ExchangePage extends StatefulWidget {
  const ExchangePage(this.lab, this.org, {super.key});
  final Lab lab;
  final String org;
  @override
  State<ExchangePage> createState() => _ExchangePageState();
}

class _ExchangePageState extends State<ExchangePage> {
  late DateTime month = DateTime(DateTime.now().year, DateTime.now().month + 1);
  String tab = 'calendar', filter = 'all';
  String? worker;
  bool busy = false, original = false;
  late Exchange book;
  String get keyMonth => monthKey(month);
  String t(String es, String en) => context.tr(es, en);
  String label(String key) => switch (key) {
    'calendar' => t('Cuadrante', 'Schedule'),
    'requests' => t('Solicitudes', 'Requests'),
    'history' => t('Histórico anual', 'Annual history'),
    'messages' => t('Notificaciones', 'Notifications'),
    'board' => t('Tablón', 'Board'),
    'rules' => t('Reglas', 'Rules'),
    'automatic' => t('Aprobar al aceptar', 'Approve on acceptance'),
    'crossSite' => t('Entre centros', 'Across sites'),
    'crossMonth' => t('Libres L entre meses', 'Off days across months'),
    'differentHours' => t('Distinta duración', 'Different lengths'),
    'notice' => t('Antelación mínima (h)', 'Minimum notice (h)'),
    'expiry' => t('Caducidad (h)', 'Expiry (h)'),
    'weekly' => t('Cambios por semana', 'Swaps per week'),
    'monthly' => t('Cambios por mes', 'Swaps per month'),
    'annual' => t('Cambios por año', 'Swaps per year'),
    'rest' => t(
      'Descanso entre jornadas (mín. 12 h)',
      'Rest between shifts (min. 12 h)',
    ),
    'weeklyRest' => t(
      'Descanso semanal (mín. 36 h)',
      'Weekly rest (min. 36 h)',
    ),
    'dailyHours' => t(
      'Máximo por jornada (h, hasta 9)',
      'Daily cap (h, up to 9)',
    ),
    'weekHours' => t('Máximo semanal (h)', 'Weekly cap (h)'),
    'yearHours' => t('Máximo anual (h)', 'Yearly cap (h)'),
    'categories' => t(
      'Categorías compatibles (A/B,B/C)',
      'Compatible categories (A/B,B/C)',
    ),
    'pending' => t('Pendiente de compañero', 'Awaiting colleague'),
    'review' => t('Pendiente de validación', 'Awaiting review'),
    'approved' => t('Aprobada', 'Approved'),
    'reject' => t('Rechazar', 'Reject'),
    'rejected' => t('Rechazada', 'Rejected'),
    'withdraw' => t('Retirar', 'Withdraw'),
    'withdrawn' => t('Retirada', 'Withdrawn'),
    'cancelled' => t('Cancelada', 'Cancelled'),
    'expired' => t('Caducada', 'Expired'),
    'undo' => t('Solicitar reversión', 'Request reversal'),
    'reverted' => t('Revertida', 'Reverted'),
    'accept' => t('Aceptar', 'Accept'),
    'approve' => t('Validar', 'Approve'),
    'sent' => t('Enviadas', 'Sent'),
    'received' => t('Recibidas', 'Received'),
    'all' => t('Todas', 'All'),
    _ => key,
  };
  String error(Object e) => switch (e is StateError ? e.message : '') {
    'draft' => t(
      'Falta el mes definitivo o hay perfiles sin cuadrante.',
      'Final schedule missing for a month or worker.',
    ),
    'policy' => t(
      'Comprueba valores, límites y categorías.',
      'Check values, limits and categories.',
    ),
    'duplicate' => t(
      'Ya hay una solicitud para estas jornadas.',
      'A request already covers these shifts.',
    ),
    'notice' || 'closed' => t(
      'Solicitud cerrada o fuera de plazo.',
      'Request closed or too late.',
    ),
    'rest' || 'hours' || 'overlap' => t(
      'Incumple descansos, jornada u horas.',
      'Rest, working time or overlap conflict.',
    ),
    'limit' => t('Límite de cambios alcanzado.', 'Swap limit reached.'),
    'stale' => t(
      'El cuadrante ha cambiado. Vuelve a abrir el laboratorio.',
      'Schedule changed. Reopen the lab.',
    ),
    _ => t(
      'No se puede completar. Comprueba permisos, jornada y compatibilidad.',
      'Unavailable. Check permissions, shifts and compatibility.',
    ),
  };
  void notify(String text) {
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
      if (mounted) notify(error(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save(String action, [TradeData data = const {}]) async {
    await widget.lab.trade(widget.org, ExchangeCommand(action, data));
    if (mounted) notify(t('Guardado en el laboratorio', 'Saved in the lab'));
  }

  Widget button(String text, Future<void> Function() task) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: FilledButton(
      onPressed: busy ? null : () => run(task),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
  String site(String id) => widget.lab.siteLabel(widget.org, id);
  String shift(TradeData slot) {
    final code = slot['code'];
    final h = shifts[code];
    if (h == null) {
      final kind = Kind.values.firstWhere((k) => k.code == code);
      return '$code · ${t(kind.es, kind.en)}';
    }
    return '$code · ${h.$1}:00–${h.$2 % 24}:00${h.$2 >= 24 ? " (+1)" : ""} · ${site(slot["site"])}';
  }

  Future<bool> confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('Cancelar', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t('Confirmar', 'Confirm')),
            ),
          ],
        ),
      ) ??
      false;
  Future<String?> ask(String title, [String value = '']) => showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextFormField(
        initialValue: value,
        onChanged: (v) => value = v,
        maxLength: 100,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(t('Cancelar', 'Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, value.trim()),
          child: Text(t('Guardar', 'Save')),
        ),
      ],
    ),
  );
  Future<void> settings() async {
    final draft = book.policy;
    String? warning;
    final result = await showDialog<TradeData>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: Text(label('rules')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  t(
                    '0 cambios = sin límite. Horas y descansos de ejemplo. Sin pares adicionales solo coincide la misma categoría.',
                    '0 swaps = unlimited. Example hours and rests. Only same category unless paired.',
                  ),
                ),
                for (final k in exchangeDefaults.keys)
                  if (exchangeDefaults[k] is bool)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(label(k)),
                      value: draft[k],
                      onChanged: (v) => refresh(() => draft[k] = v),
                    )
                  else
                    TextFormField(
                      initialValue: draft[k].toString(),
                      keyboardType: k == 'categories'
                          ? TextInputType.text
                          : TextInputType.number,
                      decoration: InputDecoration(labelText: label(k)),
                      onChanged: (v) => draft[k] = k == 'categories'
                          ? v.toUpperCase().replaceAll(' ', '')
                          : int.tryParse(v),
                    ),
                if (warning != null)
                  Text(
                    warning!,
                    style: TextStyle(color: Theme.of(ctx).colorScheme.error),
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
              onPressed: () {
                try {
                  widget.lab.exchange(widget.org).configure(draft);
                  Navigator.pop(ctx, draft);
                } catch (e) {
                  refresh(() => warning = error(e));
                }
              },
              child: Text(t('Guardar', 'Save')),
            ),
          ],
        ),
      ),
    );
    if (result != null) await save('policy', result);
  }

  Widget period({bool year = false}) => Row(
    children: [
      IconButton(
        onPressed: () => setState(
          () => month = DateTime(month.year, month.month - (year ? 12 : 1)),
        ),
        icon: const Icon(Icons.chevron_left),
      ),
      Expanded(
        child: Text(
          year
              ? month.year.toString()
              : MaterialLocalizations.of(context).formatMonthYear(month),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      IconButton(
        onPressed: () => setState(
          () => month = DateTime(month.year, month.month + (year ? 12 : 1)),
        ),
        icon: const Icon(Icons.chevron_right),
      ),
    ],
  );
  Future<void> edit(String day, String id) async {
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(day),
        children: [
          for (final code in [...shifts.keys, 'L', ...protectedCodes])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, code),
              child: Text(
                shift({
                  'code': code,
                  'site': book.calendar(id, keyMonth)[day]['site'],
                }),
              ),
            ),
        ],
      ),
    );
    if (code != null) await save('edit', {'day': day, 'id': id, 'code': code});
  }

  Future<void> offer(String day, TradeData own) async {
    var take = day;
    var desired = 'T';
    final selected = <String>{};
    List<String>? matches;
    final locations = <String, String>{};
    String? warning;
    final result = await showDialog<TradeData>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          void clear() {
            matches = null;
            warning = null;
            selected.clear();
          }

          void submit(bool post) => Navigator.pop(ctx, {
            'give': day,
            'take': take,
            'desired': desired,
            'recipients': selected.toList(),
            'post': post,
          });
          return AlertDialog(
            title: Text(t('Cambiar turno', 'Swap shift')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text("${t('Ofreces', 'Offering')} · $day\n${shift(own)}"),
                  const Divider(),
                  Text(t('Quieres recibir', 'Requested shift')),
                  OutlinedButton(
                    onPressed: () async {
                      final date = await showDatePicker(
                        context: ctx,
                        initialDate: DateTime.parse(take),
                        firstDate: DateTime.parse(
                          day,
                        ).subtract(const Duration(days: 365)),
                        lastDate: DateTime.parse(
                          day,
                        ).add(const Duration(days: 365)),
                      );
                      if (date != null && ctx.mounted) {
                        refresh(() {
                          take = dayKey(date);
                          clear();
                        });
                      }
                    },
                    child: Text(take),
                  ),
                  DropdownButton<String>(
                    value: desired,
                    isExpanded: true,
                    items: [
                      for (final entry in shifts.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(
                            '${entry.key} · ${entry.value.$1}:00–${entry.value.$2 % 24}:00',
                          ),
                        ),
                    ],
                    onChanged: (v) => refresh(() {
                      desired = v!;
                      clear();
                    }),
                  ),
                  if (take != day)
                    Text(
                      t(
                        'En días distintos, ambos descansos deben ser L.',
                        'On different dates both off days must be L.',
                      ),
                    ),
                  OutlinedButton(
                    onPressed: () => refresh(() {
                      clear();
                      try {
                        final current = widget.lab.exchange(widget.org);
                        matches = current.search(day, take, desired);
                        for (final id in matches!) {
                          locations[id] = site(
                            current.offeredSite(id, day, take, desired),
                          );
                        }
                      } catch (e) {
                        warning = error(e);
                      }
                    }),
                    child: Text(t('Buscar compatibles', 'Find matches')),
                  ),
                  if (warning != null) Text(warning!),
                  if (matches?.isEmpty == true)
                    Text(
                      t(
                        'Sin coincidencias válidas. Revisa horarios, libres, permisos y límites.',
                        'No valid matches. Check shifts, days off, permissions and limits.',
                      ),
                    ),
                  for (final id in matches ?? <String>[])
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: selected.contains(id),
                      title: Text(id),
                      subtitle: Text(locations[id]!),
                      onChanged: (v) => refresh(() {
                        if (v == true) {
                          selected.add(id);
                        } else {
                          selected.remove(id);
                        }
                      }),
                    ),
                  if (book.policy['board'] && matches?.isNotEmpty == true)
                    TextButton(
                      onPressed: () => submit(true),
                      child: Text(
                        t(
                          'Publicar para todos los compatibles',
                          'Post for all matches',
                        ),
                      ),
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
                onPressed: selected.isEmpty ? null : () => submit(false),
                child: Text(t('Enviar', 'Send')),
              ),
            ],
          );
        },
      ),
    );
    if (result != null) {
      await save('send', result);
      tab = 'requests';
      filter = 'sent';
    }
  }

  List<Widget> calendar() {
    final published = book.published(keyMonth);
    final members = book.admin ? book.employees : [book.actor];
    if (members.isEmpty) {
      return [
        if (book.admin) button(label('rules'), settings),
        Text(
          t(
            'Activa al menos dos trabajadores para probar intercambios.',
            'Activate at least two workers to try swaps.',
          ),
        ),
      ];
    }
    final String id = members.contains(worker) ? worker! : members.first;
    final days = book.exists(keyMonth) && (book.admin || published)
        ? book.calendar(id, keyMonth, original: published && original)
        : <String, dynamic>{};
    return [
      period(),
      if (!book.admin)
        Text(
          "${t('Mi cuadrante', 'My schedule')} · ${book.category(id)}",
          style: Theme.of(context).textTheme.titleMedium,
        ),
      if (book.admin) ...[
        button(label('rules'), settings),
        DropdownButton<String>(
          value: id,
          isExpanded: true,
          items: [
            for (final uid in members)
              DropdownMenuItem(value: uid, child: Text(uid)),
          ],
          onChanged: (v) => setState(() => worker = v),
        ),
        ListTile(
          title: Text("${t('Categoría', 'Category')} · ${book.category(id)}"),
          trailing: const Icon(Icons.edit),
          onTap: () => run(() async {
            final name = await ask(
              t('Código de categoría', 'Category code'),
              book.category(id),
            );
            if (name != null) {
              await save('category', {
                'id': id,
                'category': name.toUpperCase(),
              });
            }
          }),
        ),
        if (!book.exists(keyMonth))
          button(
            t('Generar borrador ficticio', 'Generate test draft'),
            () => save('draft', {'day': dayKey(month)}),
          )
        else if (!published) ...[
          Text(
            t(
              'Borrador · Toca una jornada para editarla.',
              'Draft · Tap a day to edit it.',
            ),
          ),
          button(t('Publicar definitivo', 'Publish final schedule'), () async {
            if (await confirm(
              keyMonth,
              t(
                'Se publicará para todos los perfiles del borrador. El original quedará bloqueado.',
                'Publish all draft profiles and lock the original schedule?',
              ),
            )) {
              await save('publish', {'month': keyMonth});
            }
          }),
        ],
      ],
      if (!published && !book.admin)
        Text(t('Sin cuadrante definitivo.', 'No final schedule.')),
      if (published) ...[
        Text(
          "${t('Horas del mes', 'Monthly hours')} · ${(book.scheduledMinutes(id, keyMonth, original: original) / 60).toStringAsFixed(1)} h",
        ),
        SwitchListTile(
          title: Text(t('Ver original', 'View original')),
          value: original,
          onChanged: (v) => setState(() => original = v),
        ),
        if (book.participant && !original)
          Text(
            t(
              'Toca una jornada de trabajo para ofrecerla.',
              'Tap a working day to offer it.',
            ),
          ),
        if (days.isEmpty)
          Text(
            t(
              'Perfil fuera de esta publicación.',
              'Profile not in this publication.',
            ),
          ),
      ],
      for (final entry in days.entries)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(
            backgroundColor: Color(
              Kind.values
                  .firstWhere(
                    (k) => k.code == entry.value['code'],
                    orElse: () => Kind.morning,
                  )
                  .color,
            ),
            child: Text(
              entry.key.substring(8),
              style: const TextStyle(color: Colors.black),
            ),
          ),
          title: Text(shift(entry.value)),
          subtitle: entry.value['rev'] > 0
              ? Text(t('Modificado', 'Changed'))
              : null,
          onTap: !published
              ? () => run(() => edit(entry.key, id))
              : book.participant &&
                    !original &&
                    shifts.containsKey(entry.value['code'])
              ? () => run(() => offer(entry.key, entry.value))
              : null,
        ),
    ];
  }

  String summary(TradeData r) {
    final a = r['from'], b = r['to'], x = r['give'], y = r['take'];
    return "$a · $x · ${shift(r['before'][a][x])}\n$b · $y · ${shift(r['before'][b][y])}";
  }

  String stamp(String iso) => iso.substring(0, 16).replaceFirst('T', ' ');
  Widget request(TradeData r) {
    final mine = r['from'] == book.actor, received = r['to'] == book.actor;
    final pending = r['state'] == 'pending', review = r['state'] == 'review';
    final canReview = review && r['reviewer'] == true;
    Widget action(String key) => button(label(key), () async {
      String? reason = '';
      if (key == 'reject') {
        reason = await ask(t('Motivo', 'Reason'));
        if (reason == null) return;
      } else if (!await confirm(label(key), summary(r))) {
        return;
      }
      await save(key, {'id': r['id'], 'reason': reason});
    });
    return ExpansionTile(
      key: ValueKey(r['id']),
      tilePadding: EdgeInsets.zero,
      title: Text(
        "${r['undo'] == null ? '' : t('Reversión · ', 'Reversal · ')}${label(r['state'])}",
      ),
      subtitle: Text(summary(r)),
      children: [
        if (pending || review)
          Text(
            "${t('Caduca', 'Expires')} · ${stamp(DateTime.fromMillisecondsSinceEpoch(r['expires']).toIso8601String())}",
          ),
        for (final event in r['events'])
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text("${label(event['state'])} · ${event['by']}"),
            subtitle: Text("${stamp(event['at'])} ${event['reason']}"),
          ),
        Wrap(
          spacing: 8,
          children: [
            if (mine && (pending || review)) action('withdraw'),
            if (received && pending) action('accept'),
            if (canReview) action('approve'),
            if (canReview || received && pending) action('reject'),
            if ((mine || received) &&
                r['state'] == 'approved' &&
                r['undo'] == null)
              action('undo'),
          ],
        ),
      ],
    );
  }

  List<Widget> list() {
    final rows = tab == 'board' ? book.board : book.records;
    if (tab == 'messages') {
      final messages = [
        for (final r in rows)
          for (final event in r['events']) {'request': r, 'event': event},
      ];
      messages.sort(
        (a, b) => b['event']['at'].toString().compareTo(a['event']['at']),
      );
      return [
        if (messages.isEmpty) Text(t('Sin avisos', 'No notifications')),
        for (final m in messages)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text("${label(m['event']['state'])} · ${m['event']['by']}"),
            subtitle: Text(
              "${stamp(m['event']['at'])}\n${summary(m['request'])}",
            ),
          ),
      ];
    }
    final selected = rows.where((r) {
      if (tab == 'history') {
        return r['give'].startsWith('${month.year}-') ||
            r['take'].startsWith('${month.year}-');
      }
      if (tab == 'board' || filter == 'all') return true;
      if (filter == 'sent') return r['from'] == book.actor;
      if (filter == 'received') return r['to'] == book.actor;
      return r['state'] == filter;
    }).toList();
    return [
      if (tab == 'requests')
        DropdownButton<String>(
          value: filter,
          isExpanded: true,
          items: [
            for (final k in [
              'all',
              'sent',
              'received',
              'pending',
              'review',
              'approved',
              'rejected',
              'withdrawn',
              'expired',
              'cancelled',
              'reverted',
            ])
              DropdownMenuItem(value: k, child: Text(label(k))),
          ],
          onChanged: (v) => setState(() => filter = v!),
        ),
      if (tab == 'history') period(year: true),
      if (selected.isEmpty) Text(t('Sin solicitudes', 'No requests')),
      for (final r in selected) request(r),
    ];
  }

  @override
  Widget build(BuildContext context) {
    book = widget.lab.exchange(widget.org);
    final tabs = [
      if (book.admin || widget.lab.can('roster')) 'calendar',
      'requests',
      if (book.participant && book.policy['board']) 'board',
      'messages',
      'history',
    ];
    if (!tabs.contains(tab)) tab = 'requests';
    final company = widget.lab
        .rows('orgs')
        .firstWhere((o) => o['id'] == widget.org);
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Cambios de turno', 'Shift swaps')),
        actions: [
          IconButton(
            onPressed: () => setState(() {}),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: SingleChildScrollView(
              key: ValueKey(tab),
              padding: const EdgeInsets.all(14),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: AbsorbPointer(
                    absorbing: busy,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          "${company['name']} · ${book.actor}",
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          book.policy['automatic']
                              ? t('Aprobación automática', 'Automatic approval')
                              : t(
                                  'Requiere validación del gestor',
                                  'Manager review required',
                                ),
                        ),
                        Wrap(
                          spacing: 6,
                          children: [
                            for (final k in tabs)
                              ChoiceChip(
                                label: Text(label(k)),
                                selected: k == tab,
                                onSelected: (_) => setState(() => tab = k),
                              ),
                          ],
                        ),
                        const Divider(),
                        if (busy) const LinearProgressIndicator(),
                        if (tab == 'calendar') ...calendar() else ...list(),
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
