import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:turnsync/core/lab.dart';
import 'package:turnsync/core/exchange.dart';

void main() {
  test(
    'Two local sessions see the same saved approval, never another company',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      Lab open() => Lab(prefs, clock: () => DateTime(2028, 4, 10));
      final lab = open();
      const pass = 'demo-only-234';
      await lab.start('owner', pass);
      final org = await lab.configure('orgs', 'Alfa');
      final other = await lab.configure('orgs', 'Beta');
      final site = await lab.configure('sites', 'North', org: org);
      final role = await lab.configure(
        'roles',
        'Operators',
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
      const date = '2028-05-01', month = '2028-05';
      await lab.trade(org, const ExchangeCommand('draft', {'day': date}));
      await lab.trade(org, const ExchangeCommand('publish', {'month': month}));
      lab.exit();
      await lab.login('one', pass);
      expect(() => lab.exchange(other), throwsStateError);
      await expectLater(
        lab.trade(org, const ExchangeCommand('policy', {'automatic': true})),
        throwsStateError,
      );
      await lab.trade(
        org,
        const ExchangeCommand('send', {
          'give': date,
          'take': date,
          'desired': 'T',
          'recipients': ['two'],
        }),
      );
      lab.exit();
      await lab.login('two', pass);
      final id = lab.exchange(org).records.single['id'];
      await lab.trade(org, ExchangeCommand('accept', {'id': id}));
      lab.exit();
      await lab.login('owner', pass);
      await lab.trade(org, ExchangeCommand('approve', {'id': id}));
      await prefs.reload();
      final restored = open();
      await restored.login('one', pass);
      expect(restored.exchange(org).calendar('one', month)[date]['code'], 'T');
      expect(restored.exchange(org).records.single['events'], hasLength(3));
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
