import 'roster.dart';
import 'organization.dart';

enum Field {
  worker('ID', 'ID', ['id', 'empleado', 'trabajador', 'worker', 'employee']),
  date('Fecha', 'Date', ['fecha', 'date', 'dia', 'día']),
  code('Turno', 'Shift', ['turno', 'shift', 'code', 'codigo', 'código']),
  start('Entrada', 'Start', ['inicio', 'entrada', 'start', 'desde']),
  end('Salida', 'End', ['fin', 'salida', 'end', 'hasta']),
  note('Observaciones', 'Notes', ['nota', 'observaciones', 'notes']);

  const Field(this.es, this.en, this.names);
  final String es, en;
  final List<String> names;
}

class Layout {
  final columns = <Field, int>{};
  final aliases = <String, Kind>{};
  bool header = true;
  Layout(List<String> first) {
    for (final f in Field.values) {
      columns[f] = first.indexWhere(
        (v) => f.names.contains(v.trim().toLowerCase()),
      );
    }
    header = columns.values.any((n) => n >= 0);
    if (!header) {
      for (final f in Field.values) {
        columns[f] = f.index < first.length ? f.index : -1;
      }
    }
  }

  List<String> map(List<String> row) => [
    for (final f in Field.values)
      if (columns[f]! < 0 || columns[f]! >= row.length)
        ''
      else
        row[columns[f]!].trim(),
  ];

  // One worker per row, dates in the header. Empty cells leave existing days intact.
  List<List<String>> matrix(List<List<String>> table) {
    final id = columns[Field.worker]!;
    if (id < 0) throw const FormatException();
    final result = <List<String>>[];
    for (final row in table.skip(1)) {
      for (final (index, value) in row.indexed) {
        if (index == id || value.trim().isEmpty) continue;
        result.add([
          id < row.length ? row[id] : '',
          index < table.first.length ? table.first[index] : '',
          value.trim(),
          '',
          '',
          '',
        ]);
        if (result.length > 5000) throw const FormatException();
      }
    }
    if (result.isEmpty) throw const FormatException();
    return result;
  }

  Kind? resolve(String raw) {
    final code = raw.trim().toUpperCase();
    if (aliases.containsKey(code)) return aliases[code];
    for (final k in Kind.values) {
      if ([k.code, k.en.toUpperCase(), k.es.toUpperCase()].contains(code)) {
        return k;
      }
    }
    return null;
  }
}

DateTime? parseDate(String raw, int year, int? month) {
  final serial = double.tryParse(raw);
  if (serial != null &&
      serial >= 10000 &&
      serial <= 100000 &&
      serial == serial.truncate()) {
    return DateTime.utc(1899, 12, 30).add(Duration(days: serial.toInt()));
  }
  final parts = raw.split(RegExp('[-/.]'));
  final n = parts.map((v) => int.tryParse(v) ?? -1).toList();
  int y = year, m = month ?? 0, d = n.first;
  if (n.length == 3 && parts.first.length == 4) {
    y = n.first;
    m = n[1];
    d = n.last;
  } else if (n.length == 3) {
    m = n[1];
    y = n.last;
  } else if (n.length == 2) {
    m = n.last;
  } else if (n.length != 1) {
    return null;
  }
  if (m < 1 || m > 12 || d < 1 || d > 31 || y < 1900 || y > 2200) return null;
  final result = DateTime(y, m, d);
  return result.month == m ? result : null;
}

int? parseTime(String value) {
  final number = double.tryParse(value);
  if (number != null && number >= 0 && number < 1) {
    return (number * 1440).round();
  }
  final match = RegExp(r'^(\d{1,2}):(\d{2})(?::00)?$').firstMatch(value);
  if (match == null) return null;
  final h = int.parse(match[1]!), m = int.parse(match[2]!);
  return h < 24 && m < 60 ? h * 60 + m : null;
}

enum Problem {
  worker('Trabajador desconocido', 'Unknown worker'),
  date('Fecha inválida o fuera del periodo', 'Invalid date or outside period'),
  code('Código desconocido', 'Unknown code'),
  hours('Horario incompatible', 'Incompatible hours'),
  duplicate('Fecha duplicada', 'Duplicate date'),
  grant('Concesión anual protegida', 'Protected annual grant'),
  overlap('Turnos solapados', 'Overlapping shifts');

  const Problem(this.es, this.en);
  final String es, en;
}

class RosterPreview {
  final errors = <int, Problem>{};
  final entries = <int, Entry>{};
  RosterPreview(
    Membership m,
    Layout layout,
    List<List<String>> rows,
    int year,
    int? month, {
    Roster? store,
  }) {
    if (!m.manager) throw StateError('Denied');
    final seen = <String, int>{};
    for (final (i, row) in rows.indexed) {
      final worker = row[0].trim().toUpperCase();
      final date = parseDate(row[1].trim(), year, month);
      final kind = layout.resolve(row[2]);
      if (!m.profile.workers.contains(worker)) {
        errors[i] = Problem.worker;
      } else if (date == null ||
          date.year != year ||
          month != null && date.month != month) {
        errors[i] = Problem.date;
      } else if (kind == null || !m.profile.shifts.containsKey(kind)) {
        errors[i] = Problem.code;
      } else {
        final base = m.profile.shifts[kind]!;
        final custom = row[3].isNotEmpty || row[4].isNotEmpty;
        final s = Shift(
          kind,
          custom ? parseTime(row[3]) : base.start,
          custom ? parseTime(row[4]) : base.end,
          row[5],
        );
        final key = '$worker/${iso(date)}';
        if (seen.containsKey(key)) {
          errors[seen[key]!] = Problem.duplicate;
          errors[i] = Problem.duplicate;
        } else if (!validShift(m.profile, s) ||
            custom && (s.start == null || s.end == null)) {
          errors[i] = Problem.hours;
        } else {
          seen[key] = i;
          entries[i] = (worker: worker, date: date, shift: s);
        }
      }
    }
    for (final item in entries.entries) {
      final e = item.value;
      if (store?.conflicts(m, e, annual: month == null) == true) {
        errors[item.key] = Problem.grant;
        continue;
      }
      for (final n in [-1, 1]) {
        final d = DateTime(e.date.year, e.date.month, e.date.day + n);
        final j = seen['${e.worker}/${iso(d)}'];
        final other = entries[j]?.shift ?? store?.published(m, e.worker, d);
        if (other != null &&
            (n < 0 ? overlaps(other, e.shift) : overlaps(e.shift, other))) {
          errors[item.key] = Problem.overlap;
        }
      }
    }
  }
}
