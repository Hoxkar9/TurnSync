import 'roster.dart';

const terminalHours = <String, (Kind, int, int)>{
  'm': (Kind.morning, 330, 810),
  't': (Kind.afternoon, 810, 1290),
  'N': (Kind.night, 1290, 330),
  'MG': (Kind.morning, 420, 900),
  'MG1': (Kind.morning, 480, 960),
  'm10': (Kind.morning, 600, 1080),
  'tp': (Kind.afternoon, 780, 1260),
  'TG': (Kind.afternoon, 840, 1320),
  'TG1': (Kind.afternoon, 900, 1380),
  'tr': (Kind.night, 1020, 60),
  'NG': (Kind.night, 1305, 345),
};

class PdfDay {
  final String code, site;
  final Kind? kind;
  final Shift? shift;
  const PdfDay(this.code, this.site, this.kind, this.shift);
  bool get pending => shift == null || site == '?';
  factory PdfDay.parse(
    String raw, {
    bool restricted = false,
    String rule = '',
  }) {
    final parts = raw.split(' ');
    final code = parts.first, site = parts.skip(1).join(' ');
    final rest = switch (code) {
      'L' => Kind.off,
      'LC' => Kind.agreement,
      'LV' => Kind.vacationOff,
      'F' => Kind.holiday,
      _ => code.startsWith('V') ? Kind.vacation : null,
    };
    if (rest != null) return PdfDay(code, site, rest, Shift(rest));
    final hours = terminalHours[code];
    final kind = code == 'm8' ? Kind.morning : hours?.$1;
    final match = RegExp(
      r'^([a-zA-Z0-9]+):(\d\d):(\d\d)-(\d\d):(\d\d)$',
    ).firstMatch(rule);
    if (match != null && match[1] == code && kind != null) {
      final start = int.parse(match[2]!) * 60 + int.parse(match[3]!);
      final end = int.parse(match[4]!) * 60 + int.parse(match[5]!);
      if (start < 1440 && end < 1440 && start != end) {
        return PdfDay(code, site, kind, Shift(kind, start, end));
      }
    }
    return PdfDay(
      code,
      site,
      kind,
      restricted || hours == null ? null : Shift(hours.$1, hours.$2, hours.$3),
    );
  }
}

class PdfRow {
  final List<String> data;
  final Map meta;
  // Session-only corrections, scoped to one anonymous row and one month.
  final Map<String, String> reviewed = {};
  PdfRow(this.data, this.meta);
  bool get annual => meta['annual'] == true;
  bool get restricted => meta['yellow'] == true;
  String get site => meta['site'] ?? '';
  String get category => meta['category'] ?? '';
  int get month => int.parse(data[2]);
  int get year => int.parse(data[3]);
  List<PdfDay> get days => data
      .skip(4)
      .map(
        (s) => PdfDay.parse(
          s,
          restricted: restricted,
          rule: reviewed[s.split(' ').first] ?? meta['rule'] ?? '',
        ),
      )
      .toList();
  bool matches(PdfRow other) =>
      annual != other.annual &&
      year == other.year &&
      month == other.month &&
      category.isNotEmpty &&
      category == other.category &&
      site.isNotEmpty &&
      site == other.site &&
      data.length == other.data.length;
}

class ComparedDay {
  final PdfDay annual, monthly;
  ComparedDay(this.annual, this.monthly);
  bool get conflict =>
      annual.shift?.protected == true && annual.kind != monthly.kind;
  bool get changed =>
      annual.code != monthly.code ||
      annual.site != monthly.site ||
      annual.shift?.start != monthly.shift?.start ||
      annual.shift?.end != monthly.shift?.end;
  PdfDay get effective => conflict || monthly.code.isEmpty ? annual : monthly;
}
