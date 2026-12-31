import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:turnsync/core/lab.dart';

void main() {
  test(
    'Offline onboarding, tenant boundaries, revocation and expiry',
    () async {
      SharedPreferences.setMockInitialValues({'rosters.v1': 'demo'});
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime(2027);
      final lab = Lab(prefs, clock: () => now);
      const pass = 'demo-only-234';
      await lab.start('owner', pass);
      await expectLater(lab.start('again', pass), throwsStateError);
      final a = await lab.configure('orgs', 'Alfa');
      final b = await lab.configure('orgs', 'Beta');
      final site = await lab.configure('sites', 'North', org: a);
      final other = await lab.configure('sites', 'South', org: a);
      final role = await lab.configure(
        'roles',
        'Reader',
        org: a,
        site: site,
        rights: ['team'],
      );
      final second = await lab.configure(
        'roles',
        'Reader',
        org: a,
        site: other,
      );
      await expectLater(
        lab.invite('bad', a, site: site, role: second),
        throwsStateError,
      );
      final invite = await lab.invite('boss', a, manager: true);
      lab.exit();
      await lab.activate('boss', invite, pass);
      await expectLater(lab.activate('boss', invite, pass), throwsStateError);
      await lab.login('boss', pass);
      expect(lab.rows('orgs').single['id'], a);
      await expectLater(
        lab.configure('sites', 'Wrong', org: b),
        throwsStateError,
      );
      await expectLater(
        lab.invite('another', a, manager: true),
        throwsStateError,
      );
      await lab.invite('elsewhere', a, site: other, role: second);
      final old = await lab.invite('pilot', a, site: site, role: role);
      now = now.add(const Duration(hours: 24));
      lab.exit();
      await expectLater(lab.activate('pilot', old, pass), throwsStateError);
      await lab.login('boss', pass);
      await lab.toggle('pilot');
      final fresh = await lab.renew('pilot');
      lab.exit();
      await lab.activate('pilot', fresh, pass);
      await lab.login('pilot', pass);
      expect(lab.can('team'), isTrue);
      expect(lab.rows('sites').single['id'], site);
      expect(lab.rows('users').single['id'], 'pilot');
      expect(lab.rows('events'), isEmpty);
      await expectLater(lab.assign('pilot', role), throwsStateError);
      await expectLater(
        lab.configure('roles', 'Owner', org: a, site: site),
        throwsStateError,
      );
      lab.exit();
      await lab.login('boss', pass);
      await lab.configure(
        'roles',
        'Read',
        org: a,
        id: role,
        site: site,
        rights: ['audit'],
      );
      await lab.toggle('pilot');
      lab.exit();
      await expectLater(lab.login('pilot', pass), throwsStateError);
      await lab.login('boss', pass);
      await lab.toggle('pilot');
      lab.exit();
      await lab.login('owner', pass);
      await lab.toggle(a, company: true);
      lab.exit();
      await expectLater(lab.login('boss', pass), throwsStateError);
      await expectLater(lab.login('pilot', pass), throwsStateError);
      await lab.login('owner', pass);
      await lab.toggle(a, company: true);
      lab.exit();
      await prefs.reload();
      final restored = Lab(prefs);
      expect(restored.session, isNull);
      await restored.login('pilot', pass);
      expect(restored.can('team'), isFalse);
      expect(restored.can('audit'), isTrue);
      expect(restored.rows('events').every((e) => e['site'] == site), isTrue);
      expect(prefs.getString('turnsync.lab.v1'), isNot(contains(pass)));
      restored.exit();
      await restored.login('owner', pass);
      expect(restored.rows('orgs'), hasLength(2));
      expect(restored.rows('sites'), hasLength(2));
      expect(restored.rows('roles'), hasLength(2));
      expect(
        restored
            .rows('users')
            .every(
              (m) =>
                  !m.containsKey('hash') &&
                  !m.containsKey('salt') &&
                  !m.containsKey('secret'),
            ),
        isTrue,
      );
      await restored.reset();
      expect(restored.empty, isTrue);
      expect(prefs.getString('rosters.v1'), 'demo');
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
