import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:turnsync/core/roster.dart';
import 'package:turnsync/core/importer.dart';
import 'package:turnsync/data/demo.dart';
import 'package:turnsync/features/imports.dart';
import 'package:turnsync/main.dart';

void main() {
  test('Plantilla de fechas en columnas respeta los huecos', () async {
    final m = (await const DemoDirectory().memberships('manager')).first;
    final table = [
      ['ID', '2026-01-02', '2026-12-31'],
      ['A101', 'X', ''],
      ['A102', 'M', 'L'],
    ];
    final layout = Layout(table.first);
    layout.aliases['X'] = Kind.night;
    final p = RosterPreview(m, layout, layout.matrix(table), 2026, null);
    expect(p.errors, isEmpty);
    expect(p.entries.length, 3);
    expect(p.entries[0]!.shift.overnight, isTrue);
  });

  testWidgets('Sin acceso a importación en perfil trabajador', (tester) async {
    final m = (await const DemoDirectory().memberships('demo')).first;
    await tester.pumpWidget(MaterialApp(home: ImportPage(m, [m])));
    expect(find.byIcon(Icons.lock), findsOneWidget);
    expect(find.byIcon(Icons.upload_file), findsNothing);
  });

  testWidgets('Gestión, vista previa, corrección y publicación local', (
    tester,
  ) async {
    const channel = MethodChannel('turnsync/documents');
    final messenger = tester.binding.defaultBinaryMessenger;
    final day = DateTime.now();
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => [
        ['ID', 'Fecha', 'Turno'],
        ['A101', iso(day), '?'],
      ],
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(const TurnSync());
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Iniciar sesión'));
    await tap(find.text('Trabajador · 101'));
    await tap(find.text('Gestión · 101').last);
    await tap(find.text('Entrar en la demo'));
    await tap(find.text('Importar cuadrantes'));
    await tap(find.text('Elegir archivo'));
    await tap(find.text('Vista previa'));
    await tap(find.text('Código desconocido'));
    await tester.enterText(find.byType(TextFormField).at(2), 'V');
    await tap(find.text('Guardar'));
    await tap(find.text('Publicar'));
    await tap(find.text('Confirmar'));
    final m = (await const DemoDirectory().memberships('demo')).first;
    expect(Roster.instance.mine(m, day).kind, Kind.vacation);
  });

  testWidgets(
    'La consulta privada no permite publicar ni conserva la vista al salir',
    (tester) async {
      final member = (await const DemoDirectory().memberships('manager')).first;
      const channel = MethodChannel('turnsync/documents');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'monthly');
        return {
          'monthly': [
            ['1', '1', '12', '2026', 'm T4', 'LC'],
          ],
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(MaterialApp(home: ImportPage(member, [member])));
      await tester.ensureVisible(find.text('Private monthly or annual PDF'));
      await tester.tap(find.text('Private monthly or annual PDF'));
      await tester.pumpAndSettle();
      expect(find.text('T4'), findsOneWidget);
      expect(find.text('LC'), findsOneWidget);
      expect(find.text('Publish'), findsNothing);
      await tester.tap(find.text('Discard preview'));
      await tester.pumpAndSettle();
      expect(find.text('LC'), findsNothing);
      expect(find.byType(PrivateMonthly), findsNothing);
    },
  );
}
