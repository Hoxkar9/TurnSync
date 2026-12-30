import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:turnsync/core/organization.dart';
import 'package:turnsync/core/roster.dart';
import 'package:turnsync/core/importer.dart';
import 'package:turnsync/data/demo.dart';
import 'package:turnsync/features/calendar.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

void main() {
  const directory = DemoDirectory();
  final d = DateTime(2026, 7, 14);
  final layout = Layout(['ID', 'Date', 'Code', 'Start', 'End']);
  final row = ['Z101', '2026-07-14', 'N', '22:00', '06:00', 'demo'];
  test('Noche, cómputo mensual y año bisiesto', () async {
    final m = (await directory.memberships('demo')).last;
    final night = m.profile.shifts[Kind.night]!;
    expect(night.minutes, 480);
    expect(night.overnight, isTrue);
    final totals = MonthSummary(m.profile.shifts.values.toList());
    expect(totals.worked, 4);
    expect(totals.minutes, 28 * 60);
    for (final kind in Kind.values) {
      expect(totals.count(kind), 1);
    }
    expect(Roster().month(m, DateTime(2024, 2)).days.length, 29);
  });
  test('Anual, mapeo, errores y solapamientos', () async {
    final m = (await directory.memberships('manager')).last;
    final mapping = Layout(['fecha', 'empleado', 'turno']);
    mapping.aliases['X'] = Kind.morning;
    final annual = RosterPreview(
      m,
      mapping,
      [
        mapping.map(['01/01/2026', 'Z101', 'X']),
        mapping.map(['31/12/2026', 'Z102', 'M']),
      ],
      2026,
      null,
    );
    expect(annual.errors, isEmpty);
    expect(annual.entries.length, 2);
    final p = RosterPreview(
      m,
      layout,
      [
        row,
        row,
        ['A101', '14', 'M', '', '', ''],
        ['Z101', '31/02/2026', 'M', '', '', ''],
        ['Z101', '15', 'N', '10:00', '12:00', ''],
        ['Z101', '16', '?', '', '', ''],
        ['Z102', '15', 'N', '', '', ''],
        ['Z102', '16', 'M', '05:00', '14:00', ''],
      ],
      2026,
      7,
    );
    expect(
      p.errors.values.toSet(),
      Problem.values.toSet()..remove(Problem.grant),
    );
    expect(p.errors.length, 8);
  });
  test('Solo gestor, aislamiento y actualización parcial confirmada', () async {
    final manager = (await directory.memberships('manager')).last;
    final workers = await directory.memberships('demo');
    final second = (await directory.memberships('second')).last;
    final store = Roster();
    final entries = RosterPreview(
      manager,
      layout,
      [row],
      2026,
      7,
    ).entries.values.toList();
    await expectLater(
      store.publish(workers.last, entries, confirmed: true),
      throwsStateError,
    );
    await expectLater(
      store.publish(manager, entries, confirmed: false),
      throwsStateError,
    );
    await expectLater(
      store.publish(manager, [...entries, ...entries], confirmed: true),
      throwsStateError,
    );
    await store.publish(manager, entries, confirmed: true);
    expect(store.mine(workers.last, d).note, 'demo');
    expect(store.mine(workers.first, d).note, isEmpty);
    expect(store.mine(second, d).note, isEmpty);
    for (final changeSite in [true, false]) {
      final wrong = Membership(
        manager.company,
        changeSite ? (id: 'x', companyId: 'b', name: 'test') : manager.site,
        changeSite ? manager.category : (id: 'x', companyId: 'b', code: 'test'),
        {Permission.viewRoster},
        worker: 'Z101',
      );
      expect(() => store.mine(wrong, d), throwsStateError);
    }
    final next = DateTime(2026, 7, 21);
    await store.publish(manager, [
      (worker: 'Z102', date: next, shift: const Shift(Kind.off)),
    ], confirmed: true);
    await store.publish(manager, [
      (worker: 'Z101', date: d, shift: const Shift(Kind.vacation)),
    ], confirmed: true);
    expect(store.mine(second, next).kind, Kind.off);
    expect(store.mine(workers.last, d).kind, Kind.vacation);
    expect(store.history(manager), hasLength(3));
    expect(() => store.history(second), throwsStateError);
  });
  testWidgets('Mes, año, semana, detalle y hoy', (tester) async {
    final m = (await directory.memberships('demo')).first;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        supportedLocales: const [Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: CalendarPage(m, initial: DateTime(2024, 2, 29)),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.byKey(const ValueKey('2024-02-29')));
    expect(find.textContaining('Centro · Atlas'), findsOneWidget);
    Navigator.of(tester.element(find.textContaining('Centro · Atlas'))).pop();
    await tester.pumpAndSettle();
    await tap(find.byTooltip('Año siguiente'));
    expect(find.byKey(const ValueKey('2025-02-28')), findsOneWidget);
    await tap(find.byTooltip('Siguiente'));
    expect(find.byKey(const ValueKey('2025-03-28')), findsOneWidget);
    await tap(find.text('Semana'));
    await tap(find.byTooltip('Siguiente'));
    expect(find.byKey(const ValueKey('2025-04-04')), findsOneWidget);
    await tap(find.text('Hoy'));
    expect(find.byKey(ValueKey(iso(DateTime.now()))), findsOneWidget);
  });
}
