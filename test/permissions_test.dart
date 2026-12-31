import "package:flutter/material.dart";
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
  test('A site restriction is rechecked after a role change', () {
    final member = {
      'active': true,
      'activation': false,
      'deny': <String>[],
      'allow': <String>[],
      'site': 'Central',
    };
    final rank = {
      'site': 'Central',
      'permissions': ['team'],
    };
    expect(effectiveRight('team', member, rank), isTrue);
    rank['site'] = 'Other';
    expect(effectiveRight('team', member, rank), isFalse);
  });
  testWidgets('Authentication errors do not disclose registered addresses', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox).first);
    expect(
      accountError(context, 'user-not-found'),
      accountError(context, 'wrong-password'),
    );
    expect(
      accountError(context, 'invalid-email'),
      isNot(accountError(context, 'network-request-failed')),
    );
  });
}
