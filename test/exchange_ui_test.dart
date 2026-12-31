import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:turnsync/core/lab.dart';
import 'package:turnsync/core/exchange.dart';
import 'package:turnsync/core/theme.dart';
import 'package:turnsync/features/exchange_page.dart';

void main() {
  testWidgets('Worker selects a day and sends a request on a narrow phone', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(340, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late Lab lab;
    late String org;
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      lab = Lab(await SharedPreferences.getInstance());
      const pass = 'demo-only-234';
      await lab.start('owner', pass);
      org = await lab.configure('orgs', 'Demo');
      final site = await lab.configure('sites', 'North', org: org);
      final role = await lab.configure(
        'roles',
        'Role',
        org: org,
        site: site,
        rights: ['roster', 'swap'],
      );
      final a = await lab.invite('one', org, site: site, role: role);
      final b = await lab.invite('two', org, site: site, role: role);
      lab.exit();
      await lab.activate('one', a, pass);
      await lab.activate('two', b, pass);
      await lab.login('owner', pass);
      final now = DateTime.now();
      final date = DateTime(now.year, now.month + 1);
      await lab.trade(org, ExchangeCommand('draft', {'day': dayKey(date)}));
      await lab.trade(
        org,
        ExchangeCommand('publish', {'month': monthKey(date)}),
      );
      lab.exit();
      await lab.login('one', pass);
    });
    await tester.pumpWidget(
      MaterialApp(theme: companyTheme(), home: ExchangePage(lab, org)),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String text) async {
      final item = find.text(text).first;
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    await tap('01');
    await tap('Find matches');
    await tap('two');
    await tap('Send');
    expect(lab.exchange(org).records.single['state'], 'pending');
    expect(tester.takeException(), isNull);
  });
}
