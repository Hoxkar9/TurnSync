import 'package:flutter_test/flutter_test.dart';
import 'package:turnsync/features/account.dart';

void main() {
  test(
    'Only active workers inherit known rights, with individual overrides',
    () {
      final member = <String, dynamic>{
        'active': true,
        'activation': false,
        'allow': ['team'],
        'deny': ['audit'],
      };
      final role = {
        'permissions': ['roster', 'audit', 'admin'],
      };
      expect(effectiveRight('team', member, null), isTrue);
      expect(effectiveRight('audit', member, role), isFalse);
      expect(effectiveRight('roster', member, role), isTrue);
      expect(effectiveRight('admin', member, role), isFalse);
      member['activation'] = true;
      expect(effectiveRight('team', member, null), isFalse);
      member['activation'] = false;
      member['active'] = false;
      expect(effectiveRight('roster', member, role), isFalse);
    },
  );
}
