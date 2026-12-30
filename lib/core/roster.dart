import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'organization.dart';

enum Kind {
  morning('M', 'Mañana', 'Morning', 0xfffbc44b),
  afternoon('T', 'Tarde', 'Afternoon', 0xffff945a),
  night('N', 'Noche', 'Night', 0xffb49aff),
  off('L', 'Libre', 'Off', 0xffc7d0de),
  agreement('LC', 'Libre de convenio', 'Agreement day off', 0xff90b8eb),
  vacationOff('LV', 'Libre de vacaciones', 'Vacation rest day', 0xffb5e3b1),
  vacation('V', 'Vacaciones', 'Vacation', 0xff75dfa6),
  holiday('F', 'Festivo', 'Holiday', 0xffff91ae),
  leave('P', 'Permiso', 'Leave', 0xff68cef6),
  sick('B', 'Baja', 'Sick leave', 0xfff57268),
  extra('D', 'Desturne', 'Off-roster', 0xff4ddccf);

  const Kind(this.code, this.es, this.en, this.color);
  final String code, es, en;
  final int color;
}

String pad(int n) => n.toString().padLeft(2, '0');
String iso(DateTime d) => '${d.year}-${pad(d.month)}-${pad(d.day)}';
String clock(int minutes) => '${pad(minutes ~/ 60)}:${pad(minutes % 60)}';

class Shift {
  final Kind kind;
  final int? start, end;
  final String note;
  bool get protected => [
    Kind.vacation,
    Kind.vacationOff,
    Kind.agreement,
    Kind.holiday,
  ].contains(kind);
  const Shift(this.kind, [this.start, this.end, this.note = '']);
  bool get overnight => start != null && end! < start!;
  int get minutes => start == null ? 0 : (end! - start!) % 1440;
  String get hours => start == null
      ? '—'
      : '${clock(start!)} – ${clock(end!)}${overnight ? " (+1)" : ""}';
  List<Object?> encode() => [kind.name, start, end, note];
  factory Shift.decode(List<dynamic> v) =>
      Shift(Kind.values.byName(v[0]), v[1], v[2], v[3]);
}

class Profile {
  final List<String> workers;
  final Map<Kind, Shift> shifts;
  final int offset;
  Profile(this.workers, this.offset, int first, int extra)
    : shifts = {
        for (final kind in Kind.values) kind: Shift(kind),
        Kind.morning: Shift(Kind.morning, first, first + 480),
        Kind.afternoon: Shift(Kind.afternoon, first + 480, first + 960),
        Kind.night: Shift(Kind.night, first + 960, first),
        Kind.extra: Shift(Kind.extra, extra, extra + 240),
      };
}

extension Scope on Membership {
  String get scope => '${company.id}/${site.id}/${category.id}';
  Profile get profile => profiles[scope] ?? (throw StateError('Unknown scope'));
  bool get manager => allows(site, Permission.manageTeam);
}

final profiles = {
  'a/01/1': Profile(['A101', 'A102'], 0, 420, 600),
  'b/01/2': Profile(['Z101', 'Z102'], 5, 360, 540),
};

class MonthSummary {
  final List<Shift> days;
  MonthSummary(this.days);
  int count(Kind kind) => days.where((s) => s.kind == kind).length;
  int get worked => days.where((s) => s.minutes > 0).length;
  int get minutes => days.fold(0, (n, s) => n + s.minutes);
}

typedef Entry = ({String worker, DateTime date, Shift shift});

class Roster {
  static final instance = Roster();
  Map<String, dynamic> _data = {};
  SharedPreferences? _storage;
  Future<void> load() async {
    _storage = await SharedPreferences.getInstance();
    _data = jsonDecode(_storage!.getString('rosters.v1') ?? '{}');
  }

  String _key(Membership m, String id, DateTime d) =>
      '${m.scope}/$id/${iso(d)}';

  dynamic _effective(String key) => _data[key] ?? _data['annual/$key'];

  bool indicative(Membership m, DateTime d) {
    final key = _key(m, m.worker, d);
    final annual = _data['annual/$key'];
    return annual != null &&
        !_data.containsKey(key) &&
        !Shift.decode(annual).protected;
  }

  bool conflicts(Membership m, Entry entry, {required bool annual}) {
    if (!m.manager) throw StateError('Denied');
    final key = _key(m, entry.worker, entry.date);
    final previous = _data['annual/$key'];
    final monthly = _data[key];
    return (previous != null &&
            Shift.decode(previous).protected &&
            Shift.decode(previous).kind != entry.shift.kind) ||
        (annual &&
            entry.shift.protected &&
            monthly != null &&
            Shift.decode(monthly).kind != entry.shift.kind);
  }

  Shift mine(Membership m, DateTime d) {
    if (!m.allows(m.site, Permission.viewRoster) ||
        !m.profile.workers.contains(m.worker)) {
      throw StateError('Denied');
    }
    final value = _effective(_key(m, m.worker, d));
    if (value != null) return Shift.decode(value);
    const cycle = 'MMTTNNLLMMTTNNLLVVFPLBDL';
    final days = DateTime.utc(
      d.year,
      d.month,
      d.day,
    ).difference(DateTime.utc(2024)).inDays;
    final code =
        cycle[(days +
                m.profile.offset +
                m.profile.workers.indexOf(m.worker) * 2) %
            cycle.length];
    return m.profile.shifts.values.firstWhere((s) => s.kind.code == code);
  }

  MonthSummary month(Membership m, DateTime d) => MonthSummary([
    for (int i = 1; i <= DateTime(d.year, d.month + 1, 0).day; i++)
      mine(m, DateTime(d.year, d.month, i)),
  ]);

  List<dynamic> history(Membership m) {
    if (!m.manager) throw StateError('Denied');
    return List.unmodifiable(_data['log/${m.scope}'] ?? []);
  }

  Shift? published(Membership m, String worker, DateTime date) {
    if (!m.manager || !m.profile.workers.contains(worker)) {
      throw StateError("Denied");
    }
    final v = _effective(_key(m, worker, date));
    return v == null ? null : Shift.decode(v);
  }

  bool exists(Membership m, Entry e) =>
      m.manager && _effective(_key(m, e.worker, e.date)) != null;

  Future<void> publish(
    Membership m,
    List<Entry> entries, {
    required bool confirmed,
    bool annual = false,
  }) async {
    if (!m.manager || !confirmed || entries.isEmpty) throw StateError('Denied');
    final prefix = annual ? 'annual/' : '';
    final updates = <String, dynamic>{};
    for (final e in entries) {
      if (conflicts(m, e, annual: annual)) throw StateError('Protected grant');
      final key = prefix + _key(m, e.worker, e.date);
      if (!m.profile.workers.contains(e.worker) ||
          updates.containsKey(key) ||
          !m.profile.shifts.containsKey(e.shift.kind) ||
          !validShift(m.profile, e.shift)) {
        throw StateError('Invalid entry');
      }
      updates[key] = e.shift.encode();
    }
    for (final e in entries) {
      if (e.shift.start == null) continue;
      for (final delta in [-1, 1]) {
        final d = DateTime(e.date.year, e.date.month, e.date.day + delta);
        final key = _key(m, e.worker, d);
        final other = annual
            ? (_data[key] ?? updates['annual/$key'] ?? _data['annual/$key'])
            : (updates[key] ?? _effective(key));
        if (other == null) continue;
        final adjacent = Shift.decode(other);
        if (overlaps(
          delta == -1 ? adjacent : e.shift,
          delta == -1 ? e.shift : adjacent,
        )) {
          throw StateError('Overlap');
        }
      }
    }
    final event = {
      'actor': m.worker,
      'annual': annual,
      'at': DateTime.now().toUtc().toIso8601String(),
      'dates': updates.keys.toList(),
      'previous': {
        for (final k in updates.keys)
          if (_data.containsKey(k)) k: _data[k],
      },
      'notifyPending': entries.map((e) => e.worker).toSet().toList(),
    };
    final next = {
      ..._data,
      ...updates,
      'log/${m.scope}': [event, ...history(m)],
    };
    if (_storage != null &&
        !await _storage!.setString('rosters.v1', jsonEncode(next))) {
      throw StateError('Storage');
    }
    _data = next;
  }
}

bool overlaps(Shift a, Shift b) =>
    a.overnight && b.start != null && a.end! > b.start!;
bool validShift(Profile p, Shift s) {
  if (p.shifts[s.kind]?.start == null) return s.start == null && s.end == null;
  return s.start != null &&
      s.end != null &&
      s.start! >= 0 &&
      s.start! < 1440 &&
      s.end! >= 0 &&
      s.end! < 1440 &&
      s.minutes > 0 &&
      s.minutes <= 960 &&
      (s.kind == Kind.night) == s.overnight;
}
