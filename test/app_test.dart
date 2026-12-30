import 'package:turnsync/features/calendar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:turnsync/core/organization.dart';
import 'package:turnsync/core/strings.dart';
import 'package:turnsync/data/demo.dart';
import 'package:turnsync/features/menu.dart';
import 'package:turnsync/main.dart';

void main() {
  test('Los permisos se limitan a la empresa y al centro', () async {
    const directory = DemoDirectory();
    final list = await directory.memberships('demo');
    expect(list.first.allows(list.first.site, Permission.requestSwap), isTrue);
    expect(list.first.allows(list.last.site, Permission.requestSwap), isFalse);
    expect(list.last.allows(list.last.site, Permission.requestSwap), isFalse);
    expect(await directory.memberships('unknown'), isEmpty);
    expect(
      () => Membership(
        list.first.company,
        list.last.site,
        list.first.category,
        {},
      ),
      throwsArgumentError,
    );
  });

  for (final size in [const Size(320, 568), const Size(1280, 800)]) {
    testWidgets('Navegación en $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const TurnSync());

      Future<void> tap(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('Iniciar sesión');
      await tap('Zenit');
      await tap('Entrar en la demo');
      expect(find.text('Zenit · Nova'), findsOneWidget);
      expect(find.byType(ListTile), findsNWidgets(7));
      for (final section in Section.values) {
        await tap(section.es);
        expect(
          find.byType(section == Section.roster ? CalendarPage : SectionPage),
          findsOneWidget,
        );
        expect(find.text(section.es), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.text('Menú principal'), findsOneWidget);
      }
      await tester.tap(find.byTooltip('Cerrar sesión'));
      await tester.pumpAndSettle();
      await tap('English');
      await tap('Sign in');
      await tap('Enter demo');
      expect(find.text('My schedule'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
