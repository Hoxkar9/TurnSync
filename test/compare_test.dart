import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:turnsync/features/private_calendar.dart';

void main() {
  testWidgets('Siete columnas y comparación con fila elegida y LC protegido', (
    tester,
  ) async {
    const channel = MethodChannel('turnsync/documents');
    final messenger = tester.binding.defaultBinaryMessenger;
    const scope = {'site': 'T123', 'category': 'C'};
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => {
        'monthly': [
          ['1', '1', '2', '2028', 't T4', 'L', 't', ...List.filled(26, 'L')],
        ],
        'meta': [scope],
      },
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      MaterialApp(
        home: PrivateMonthly(
          [
            ['1', '2', '2', '2028', 'm', 'L', 'LC', ...List.filled(26, 'L')],
          ],
          meta: const [
            {...scope, 'annual': true},
          ],
        ),
      ),
    );
    Future<void> tap(String text) async {
      final target = find.text(text).last;
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    expect(
      tester.widget<Table>(find.byType(Table)).children.first.children.length,
      7,
    );
    await tap('Compare with monthly PDF');
    await tap('Row to compare');
    await tap('Page 1 · Row 1');
    expect(find.textContaining('1 conflicts'), findsOneWidget);
    expect(find.text('LC'), findsOneWidget);
    expect(find.text('T4'), findsOneWidget);
    expect(find.text('29'), findsOneWidget);
    expect(find.text('Publish'), findsNothing);
  });
}
