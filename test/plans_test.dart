import 'package:flutter_test/flutter_test.dart';
import 'package:turnsync/core/roster.dart';
import 'package:turnsync/core/private_schedule.dart';
import 'package:turnsync/core/importer.dart';
import 'package:turnsync/data/demo.dart';

void main() {
  test('Especiales, terminal alternativa, reducción y horas sin confirmar', () {
    final night = PdfDay.parse('NG T4');
    expect(night.site, 'T4');
    expect(night.shift!.minutes, 480);
    expect(PdfDay.parse('tr T123').shift!.overnight, isTrue);
    expect(
      PdfDay.parse(
        'm8',
        restricted: true,
        rule: 'm8:08:00-15:00',
      ).shift!.minutes,
      420,
    );
    expect(PdfDay.parse('m8').pending, isTrue);
    expect(PdfDay.parse('m', restricted: true).pending, isTrue);
    expect(PdfDay.parse('m10').shift!.start, 600);
    expect(PdfDay.parse('VTG1').kind, Kind.vacation);
    expect(PdfDay.parse('LC').kind, Kind.agreement);
    expect(PdfDay.parse('LV').kind, Kind.vacationOff);
  });
  test('Comparación solo entre periodos y destinos compatibles', () {
    PdfRow row(bool annual, String category, String site, String year) =>
        PdfRow(
          ['1', '1', '2', year, 'm'],
          {'annual': annual, 'category': category, 'site': site},
        );
    final a = row(true, 'C', 'T123', '2027');
    expect(a.matches(row(false, 'C', 'T123', '2027')), isTrue);
    expect(a.matches(row(false, 'D', 'T123', '2027')), isFalse);
    expect(a.matches(row(false, 'C', 'T4/T4S', '2027')), isFalse);
    expect(a.matches(row(false, 'C', 'T123', '2026')), isFalse);
    expect(
      ComparedDay(PdfDay.parse('m'), PdfDay.parse('t')).effective.code,
      't',
    );
    for (final code in ['Vt', 'LV', 'F', 'LC']) {
      final diff = ComparedDay(PdfDay.parse(code), PdfDay.parse('t'));
      expect(diff.conflict, isTrue);
      expect(diff.effective.code, code);
    }
  });
  test(
    'La publicación mensual sustituye turnos orientativos, nunca concesiones',
    () async {
      final store = Roster();
      final m = (await const DemoDirectory().memberships('manager')).first;
      final day = DateTime(2027, 2, 1);
      final protectedDay = DateTime(2027, 2, 2);
      Entry entry(DateTime d, Kind k) =>
          (worker: m.worker, date: d, shift: m.profile.shifts[k]!);
      await store.publish(
        m,
        [entry(day, Kind.morning), entry(protectedDay, Kind.agreement)],
        confirmed: true,
        annual: true,
      );
      expect(store.indicative(m, day), isTrue);
      expect(store.indicative(m, protectedDay), isFalse);
      final preview = RosterPreview(
        m,
        Layout(['ID', 'Date', 'Code']),
        [
          [m.worker, '2', 'T', '', '', ''],
        ],
        2027,
        2,
        store: store,
      );
      expect(preview.errors[0], Problem.grant);
      await expectLater(
        store.publish(m, [
          entry(day, Kind.afternoon),
          entry(protectedDay, Kind.off),
        ], confirmed: true),
        throwsStateError,
      );
      expect(store.mine(m, day).kind, Kind.morning);
      await store.publish(m, [entry(day, Kind.afternoon)], confirmed: true);
      expect(store.mine(m, day).kind, Kind.afternoon);
      expect(store.indicative(m, day), isFalse);
      expect(store.mine(m, protectedDay).kind, Kind.agreement);
      await expectLater(
        store.publish(
          m,
          [entry(day, Kind.holiday)],
          annual: true,
          confirmed: true,
        ),
        throwsStateError,
      );
    },
  );
}
