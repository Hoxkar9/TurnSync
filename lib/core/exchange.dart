import 'dart:convert';

typedef TradeData = Map<String, dynamic>;
T _copy<T>(T value) => jsonDecode(jsonEncode(value)) as T;
void _check(bool ok, [String why = 'denied']) {
  if (!ok) throw StateError(why);
}

String dayKey(DateTime day) => day.toIso8601String().substring(0, 10);
String monthKey(DateTime day) => dayKey(day).substring(0, 7);
const shifts = {
  'M': (6, 14),
  'T': (14, 22),
  'N': (22, 30),
  'E': (5, 13),
  'M8': (8, 16),
  'M10': (10, 18),
  'H': (8, 14),
};
const protectedCodes = ['LC', 'V', 'B', 'P', 'F', 'LV', 'D'];
const exchangeDefaults = <String, dynamic>{
  'automatic': false,
  'board': false,
  'crossSite': true,
  'differentHours': false,
  'crossMonth': false,
  'categories': '',
  'notice': 0,
  'expiry': 72,
  'weekly': 0,
  'monthly': 0,
  'annual': 0,
  'rest': 12,
  'weeklyRest': 36,
  'dailyHours': 9,
  'weekHours': 40,
  'yearHours': 1800,
};

/// Input is a trusted snapshot of ONE company. Actions work on a private copy.
/// Only the filtered views may be returned to a caller.
class Exchange {
  Exchange({
    required this.actor,
    required this.now,
    required this.company,
    required TradeData people,
    required TradeData state,
  }) : _people = _copy(people),
       _state = _copy(state) {
    _check(
      _people[actor]?['active'] == true && _people[actor]['org'] == company,
    );
    for (final name in ['policy', 'months', 'requests', 'categories']) {
      _state.putIfAbsent(name, () => <String, dynamic>{});
    }
    _state.putIfAbsent('log', () => <dynamic>[]);
  }
  final String actor, company;
  final DateTime now;
  final TradeData _people, _state;
  TradeData get _months => _state['months'];
  TradeData get _requests => _state['requests'];
  TradeData get _categories => _state['categories'];
  TradeData get policy => {
    ...exchangeDefaults,
    ..._state['policy'] as TradeData,
  };
  bool get admin => _people[actor]['admin'] == true;
  bool _right(String id, String right) =>
      _people[id]?['org'] == company &&
      _people[id]['active'] == true &&
      _people[id]['rights'].contains(right);
  bool _worker(String id) =>
      _right(id, 'roster') &&
      _right(id, 'swap') &&
      _people[id]['admin'] != true;
  bool get participant => _worker(actor);
  bool get reviewer => admin || _right(actor, 'validate');
  bool _review(TradeData r) =>
      reviewer &&
      actor != r['from'] &&
      actor != r['to'] &&
      (admin ||
          (_people[r['from']]['site'] == _people[actor]['site'] &&
              _people[r['to']]['site'] == _people[actor]['site'] &&
              r['before'][r['from']][r['give']]['site'] ==
                  _people[actor]['site'] &&
              r['before'][r['to']][r['take']]['site'] ==
                  _people[actor]['site']));
  String _id() => '${_state['seq'] = (_state['seq'] ?? 0) + 1}';
  String category(String id) {
    _check(admin || id == actor);
    return _category(id);
  }

  String _category(String id) => _categories[id] ?? 'A';
  List<String> get employees {
    _check(admin);
    return _people.keys
        .where(
          (id) =>
              _people[id]['org'] == company &&
              _people[id]['admin'] != true &&
              _people[id]['active'] == true,
        )
        .toList()
      ..sort();
  }

  void configure(TradeData changes) {
    _check(admin);
    final next = {...policy, ...changes};
    for (final entry in next.entries) {
      final d = exchangeDefaults[entry.key], v = entry.value;
      _check(d != null && v.runtimeType == d.runtimeType, 'policy');
      if (v is int) _check(v >= 0 && v <= 100000, 'policy');
    }
    _check(
      next['rest'] >= 12 &&
          next['weeklyRest'] >= 36 &&
          next['dailyHours'] >= 1 &&
          next['dailyHours'] <= 9 &&
          next['weekHours'] >= 1 &&
          next['yearHours'] >= 1 &&
          next['expiry'] >= 1,
      'policy',
    );
    _check(
      (next['categories'] as String)
          .split(',')
          .every(
            (pair) =>
                pair.isEmpty ||
                RegExp(r'^[A-Z0-9_]+/[A-Z0-9_]+$').hasMatch(pair),
          ),
      'policy',
    );
    if (!next['board']) {
      for (final r in _requests.values) {
        if (r['board'] == true && r['state'] == 'pending') {
          _mark(r, 'cancelled');
        }
      }
    }
    _state['policy'] = next;
    _record('policy', {'policy': next});
  }

  void setCategory(String id, String category) {
    _check(
      admin &&
          employees.contains(id) &&
          RegExp(r'^[A-Z0-9_]{1,32}$').hasMatch(category),
      'policy',
    );
    _categories[id] = category;
    _record('category', {'worker': id, 'category': category});
  }

  bool published(String month) => _months[month]?['final'] == true;
  bool exists(String month) => _months.containsKey(month);
  void draft(DateTime month) {
    final key = monthKey(month);
    _check(admin && !published(key) && employees.isNotEmpty, 'draft');
    final days = DateTime(month.year, month.month + 1, 0).day;
    final workers = employees;
    final plan = <String, dynamic>{};
    for (var i = 0; i < workers.length; i++) {
      final uid = workers[i];
      final code = ['M', 'T', 'T', 'N', 'H'][i % 5];
      final data = <String, dynamic>{};
      for (var n = 1; n <= days; n++) {
        final date = dayKey(DateTime(month.year, month.month, n));
        final ordinary = switch (n % 7) {
          1 => code,
          5 => i.isEven ? 'L' : code,
          3 => i.isEven ? code : 'L',
          _ => 'L',
        };
        data[date] = _slot(
          n == 12
              ? 'LC'
              : n == 19
              ? 'V'
              : ordinary,
          _people[uid]['site'],
          0,
        );
      }
      plan[uid] = data;
    }
    _months[key] = {'final': false, 'plan': plan};
    _record('draft', {'month': key});
  }

  TradeData _slot(String code, String site, int rev) => {
    'code': code,
    'site': site,
    'rev': rev,
  };
  void edit(String id, String day, String code) {
    _check(
      admin &&
          (shifts.containsKey(code) ||
              protectedCodes.contains(code) ||
              code == 'L'),
    );
    final month = _months[day.substring(0, 7)];
    _check(
      month != null &&
          month['final'] == false &&
          month['plan'][id]?[day] != null,
      'draft',
    );
    month['plan'][id][day]['code'] = code;
    _record('edit', {'worker': id, 'day': day, 'code': code});
  }

  void publish(String key) {
    _check(admin && exists(key) && !published(key), 'draft');
    final m = _months[key];
    m['original'] = _copy<TradeData>(m['plan']);
    m['final'] = true;
    _record('publish', {'month': key});
  }

  TradeData calendar(String id, String month, {bool original = false}) {
    _check(
      admin || (actor == id && _right(actor, 'roster') && published(month)),
    );
    return _copy<TradeData>(
      _months[month]?[original ? 'original' : 'plan']?[id] ??
          <String, dynamic>{},
    );
  }

  int scheduledMinutes(String id, String month, {bool original = false}) {
    final days = calendar(id, month, original: original);
    var total = 0;
    for (final entry in days.entries) {
      final h = shifts[entry.value['code']];
      if (h != null) {
        total += _start(
          entry.key,
          h.$2,
        ).difference(_start(entry.key, h.$1)).inMinutes;
      }
    }
    return total;
  }

  TradeData _read(String id, String day) {
    final month = day.substring(0, 7);
    final slot = _months[month]?['plan']?[id]?[day];
    _check(published(month) && slot != null, 'draft');
    return slot;
  }

  List<String> _days(TradeData r) =>
      <String>{r['give'], r['take']}.toList()..sort();
  bool _open(TradeData r) => ['pending', 'review'].contains(r['state']);
  int get _time => now.millisecondsSinceEpoch;
  void _record(String action, TradeData detail) {
    (_state['log'] as List).add({
      'action': action,
      'at': now.toIso8601String(),
      'actor': action == 'expired' ? 'system' : actor,
      ...detail,
    });
  }

  void _mark(TradeData r, String state, {String reason = ''}) {
    r['state'] = state;
    final event = {
      'state': state,
      'at':
          (state == 'expired'
                  ? DateTime.fromMillisecondsSinceEpoch(r['expires'])
                  : now)
              .toIso8601String(),
      'by': state == 'expired' ? 'system' : actor,
      'reason': reason,
    };
    r['events'].add(event);
    _record(state, {'request': r['id'], ...event});
  }

  void expire() {
    for (final row in _requests.values) {
      if (_open(row) && _time >= row['expires']) _mark(row, 'expired');
    }
  }

  List<TradeData> get records {
    expire();
    return _requests.values
        .cast<TradeData>()
        .where((r) => r['from'] == actor || r['to'] == actor || _review(r))
        .map((r) => _copy<TradeData>({...r, 'reviewer': _review(r)}))
        .toList()
        .reversed
        .toList();
  }

  List<TradeData> get board {
    if (!participant || !policy['board']) return [];
    return records
        .where(
          (r) =>
              r['board'] == true && r['state'] == 'pending' && r['to'] == actor,
        )
        .toList();
  }

  TradeData _proposal(
    String to,
    String give,
    String take,
    String desired, {
    String? undo,
  }) {
    _check(participant && actor != to && _worker(to));
    final r = <String, dynamic>{
      'from': actor,
      'to': to,
      'give': give,
      'take': take,
      'undo': undo,
      'desired': desired,
    };
    final before = <String, dynamic>{};
    for (final id in [actor, to]) {
      before[id] = <String, dynamic>{
        for (final d in _days(r)) d: _copy(_read(id, d)),
      };
    }
    r['before'] = before;
    _validate(r);
    return r;
  }

  List<String> search(String give, String take, String desired) {
    expire();
    _check(participant);
    _read(actor, give);
    _read(actor, take);
    final out = <String>[];
    for (final id in _people.keys) {
      if (id == actor || !_worker(id)) continue;
      try {
        _proposal(id, give, take, desired);
        out.add(id);
      } on StateError {
        continue;
      }
    }
    return out..sort();
  }

  String offeredSite(String id, String give, String take, String desired) {
    _proposal(id, give, take, desired);
    return _read(id, take)['site'];
  }

  void send(
    String give,
    String take,
    String desired,
    List<String> recipients, {
    bool post = false,
  }) {
    expire();
    _check(!post || policy['board'] == true);
    final ids = post ? search(give, take, desired) : recipients;
    _check(ids.isNotEmpty && ids.toSet().length == ids.length, 'duplicate');
    final batch = ids.map((to) => _proposal(to, give, take, desired)).toList();
    final group = _id();
    for (final row in batch) {
      _insert(row, group, post);
    }
  }

  void _insert(TradeData r, String group, bool post) {
    final deadline = now.add(Duration(hours: policy['expiry']));
    final first = _first(r).subtract(Duration(hours: policy['notice']));
    r.addAll({
      'id': _id(),
      'group': group,
      'board': post,
      'events': <dynamic>[],
      'expires':
          (deadline.isBefore(first) ? deadline : first).millisecondsSinceEpoch,
    });
    _requests[r['id']] = r;
    _mark(r, 'pending');
  }

  DateTime _start(String day, int h) {
    final d = DateTime.parse(day);
    return DateTime(d.year, d.month, d.day, h);
  }

  DateTime _first(TradeData r) {
    final d = _days(r).first;
    final slots = [
      for (final id in [r['from'], r['to']])
        shifts[_read(id, d)['code']]?.$1 ?? 24,
    ];
    return _start(d, slots.reduce((a, b) => a < b ? a : b));
  }

  void _validate(TradeData r) {
    final String a = r['from'], b = r['to'], x = r['give'], y = r['take'];
    final p = policy;
    _check(a != b && _worker(a) && _worker(b));
    _check(p['crossSite'] || _people[a]['site'] == _people[b]['site'], 'site');
    final ca = _category(a), cb = _category(b);
    final pairs = p['categories'].split(',');
    _check(
      ca == cb || pairs.contains('$ca/$cb') || pairs.contains('$cb/$ca'),
      'category',
    );
    _check(_first(r).isAfter(now.add(Duration(hours: p['notice']))), 'notice');
    final days = _days(r);
    for (final id in [a, b]) {
      for (final day in days) {
        final slot = _read(id, day);
        _check(slot['rev'] == r['before'][id][day]['rev'], 'stale');
        _check(
          shifts.containsKey(slot['code']) || slot['code'] == 'L',
          'protected',
        );
        _check(p['crossSite'] || slot['site'] == _people[id]['site'], 'site');
      }
    }
    final from = _read(a, x), to = _read(b, y);
    _check(to['code'] == r['desired'], 'stale');
    if (x != y) {
      _check(
        p['crossMonth'] || x.substring(0, 7) == y.substring(0, 7),
        'month',
      );
      _check(
        _read(a, y)['code'] == 'L' && _read(b, x)['code'] == 'L',
        'protected',
      );
    }
    final one = shifts[from['code']], two = shifts[to['code']];
    _check(one != null && two != null, 'protected');
    _check(x != y || one != two || from['site'] != to['site'], 'identical');
    _check(
      p['differentHours'] || one!.$2 - one.$1 == two!.$2 - two.$1,
      'duration',
    );
    for (final other in _requests.values) {
      if (!_open(other) ||
          other['group'] == r['group'] ||
          !_days(other).any(days.contains)) {
        continue;
      }
      _check(
        ![other['from'], other['to']].any((id) => id == a || id == b),
        'duplicate',
      );
    }
    for (final id in [a, b]) {
      if (r['undo'] == null) _limits(id, days);
      _validateHours(id, {
        for (final day in days) day: _read(id == a ? b : a, day),
      });
    }
  }

  String _period(String day, String type) {
    final d = DateTime.parse(day);
    return switch (type) {
      'weekly' => dayKey(DateTime(d.year, d.month, d.day - d.weekday + 1)),
      'monthly' => day.substring(0, 7),
      _ => day.substring(0, 4),
    };
  }

  void _limits(String id, List<String> days) {
    for (final key in ['weekly', 'monthly', 'annual']) {
      final int limit = policy[key];
      if (limit == 0) continue;
      for (final day in days) {
        final period = _period(day, key);
        final count = _requests.values
            .where(
              (r) =>
                  r['undo'] == null &&
                  r['state'] == 'approved' &&
                  (r['from'] == id || r['to'] == id) &&
                  _days(r).any((d) => _period(d, key) == period),
            )
            .length;
        _check(count < limit, 'limit');
      }
    }
  }

  void _validateHours(String id, Map<String, TradeData> changes) {
    final work = <String, dynamic>{};
    for (final m in _months.values) {
      if (m['final'] == true && m['plan'][id] != null) {
        work.addAll(m['plan'][id]);
      }
    }
    work.addAll(changes);
    final p = policy;
    final intervals = <(DateTime, DateTime, String)>[];
    final totals = <String, int>{};
    final affected = changes.keys.toSet();
    for (final day in work.keys.toList()..sort()) {
      final hours = shifts[work[day]['code']];
      if (hours == null) continue;
      final start = _start(day, hours.$1), end = _start(day, hours.$2);
      if (intervals.isNotEmpty) {
        final last = intervals.last;
        if (changes.containsKey(day) || changes.containsKey(last.$3)) {
          _check(!start.isBefore(last.$2), 'overlap');
          _check(
            start.difference(last.$2) >= Duration(hours: p['rest']),
            'rest',
          );
        }
      }
      intervals.add((start, end, day));
      final minutes = end.difference(start).inMinutes;
      _check(
        !changes.containsKey(day) || minutes <= p['dailyHours'] * 60,
        'hours',
      );
      // A Sunday night can consume hours of the following week/year.
      var cursor = start;
      while (cursor.isBefore(end)) {
        final next = DateTime(cursor.year, cursor.month, cursor.day + 1);
        final stop = next.isBefore(end) ? next : end;
        final date = dayKey(cursor);
        if (changes.containsKey(day)) {
          affected.add(date);
        }
        for (final k in ['weekly', 'annual']) {
          final key = _period(date, k);
          totals[key] = (totals[key] ?? 0) + stop.difference(cursor).inMinutes;
        }
        cursor = stop;
      }
    }
    for (final day in affected) {
      final week = _period(day, 'weekly');
      _check(
        (totals[week] ?? 0) <= p['weekHours'] * 60 &&
            (totals[day.substring(0, 4)] ?? 0) <= p['yearHours'] * 60,
        'hours',
      );
      final start = DateTime.parse(week);
      final end = DateTime(start.year, start.month, start.day + 7);
      var cursor = start;
      var gap = 0;
      for (final item in intervals) {
        if (!item.$2.isAfter(start) || !item.$1.isBefore(end)) continue;
        final diff = item.$1.difference(cursor).inMinutes;
        if (diff > gap) gap = diff;
        cursor = item.$2;
      }
      final tail = end.difference(cursor).inMinutes;
      _check((tail > gap ? tail : gap) >= p['weeklyRest'] * 60, 'rest');
    }
  }

  void respond(String id, String action, {String reason = ''}) {
    expire();
    final r = _requests[id];
    _check(r != null);
    final a = r['from'], b = r['to'];
    if (action == 'undo') {
      _check(
        r['state'] == 'approved' &&
            r['undo'] == null &&
            (actor == a || actor == b),
      );
      for (final user in [a, b]) {
        for (final d in _days(r)) {
          _check(
            _read(user, d)['rev'] == r['before'][user][d]['rev'] + 1,
            'stale',
          );
        }
      }
      final other = actor == a ? b : a;
      final String give = actor == a ? r['take'] : r['give'],
          take = actor == a ? r['give'] : r['take'];
      final reversal = _proposal(
        other,
        give,
        take,
        _read(other, take)['code'],
        undo: id,
      );
      _insert(reversal, _id(), false);
      return;
    }
    _check(_open(r), 'closed');
    final pending = r['state'] == 'pending';
    if (action == 'withdraw') {
      _check(actor == a);
      _mark(r, 'withdrawn');
      return;
    }
    if (action == 'reject') {
      _check(pending ? actor == b : _review(r));
      _mark(r, 'rejected', reason: reason);
      return;
    }
    _check(
      pending
          ? actor == b && action == 'accept'
          : _review(r) && action == 'approve',
    );
    _validate(r);
    if (pending) {
      _mark(r, 'review');
      for (final sibling in _requests.values) {
        if (sibling['id'] != id &&
            sibling['group'] == r['group'] &&
            _open(sibling)) {
          _mark(sibling, 'cancelled');
        }
      }
      if (!policy['automatic']) return;
    }
    for (final day in _days(r)) {
      final plan = _months[day.substring(0, 7)]['plan'];
      for (final user in [a, b]) {
        final other = r['before'][user == a ? b : a][day];
        plan[user][day] = _slot(
          other['code'],
          other['code'] == 'L' ? _people[user]['site'] : other['site'],
          r['before'][user][day]['rev'] + 1,
        );
      }
    }
    _mark(r, 'approved');
    if (r['undo'] != null) _mark(_requests[r['undo']], 'reverted');
  }
}

/// Boundary for a future trusted Dart service. The storage adapter has to
/// resolve identity/permissions and read the complete versioned snapshot in
/// the same transaction. The client never supplies the snapshot or actor.
abstract interface class ExchangeStore {
  Future<void> transaction(
    String company,
    TradeData Function(Exchange current) reduce,
  );
}

class ExchangeCommand {
  final String action;
  final TradeData fields;
  const ExchangeCommand(this.action, [this.fields = const {}]);
  Future<void> submit(ExchangeStore store, String company) =>
      store.transaction(company, (current) {
        final f = fields;
        current.expire();
        switch (action) {
          case 'policy':
            current.configure(f);
          case 'category':
            current.setCategory(f['id'], f['category']);
          case 'draft':
            current.draft(DateTime.parse(f['day']));
          case 'publish':
            current.publish(f['month']);
          case 'edit':
            current.edit(f['id'], f['day'], f['code']);
          case 'send':
            current.send(
              f['give'],
              f['take'],
              f['desired'],
              List<String>.from(f['recipients']),
              post: f['post'] == true,
            );
          case 'refresh':
            break;
          default:
            current.respond(f['id'], action, reason: f['reason'] ?? '');
        }
        return _copy(current._state);
      });
}
