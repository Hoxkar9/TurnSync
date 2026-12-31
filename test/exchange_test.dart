import 'package:flutter_test/flutter_test.dart';
import 'package:turnsync/core/exchange.dart';

const d = '2028-05-01', month = '2028-05';

class Store implements ExchangeStore {
  String actor = 'manager';
  DateTime now = DateTime(2028, 4, 10);
  TradeData data = {};
  final TradeData members = {
    for (final id in ['a', 'b', 'c', 'd', 'e', 'manager', 'foreign'])
      id: {
        'active': true,
        'admin': id == 'manager',
        'site': id == 'b' ? 'T4' : 'T123',
        'org': id == 'foreign' ? 'other' : 'X',
        'rights': ['roster', 'swap'],
      },
  };
  Exchange asUser(String id) =>
      Exchange(actor: id, company: 'X', now: now, people: members, state: data);
  @override
  Future<void> transaction(
    String company,
    TradeData Function(Exchange) reduce,
  ) async {
    data = reduce(asUser(actor));
  }

  Future<void> act(String id, String action, [TradeData fields = const {}]) {
    actor = id;
    return ExchangeCommand(action, fields).submit(this, 'X');
  }

  Future<void> publish() => act('manager', 'publish', {'month': month});
  Future<void> offer({
    List<String> to = const ['b'],
    String day = d,
    String? take,
    String code = 'T',
    bool post = false,
  }) => act('a', 'send', {
    'give': day,
    'take': take ?? day,
    'desired': code,
    'recipients': to,
    'post': post,
  });
  String get first => asUser('a').records.last['id'];
  Future<void> reply(String who, String action, [String? id]) =>
      act(who, action, {'id': id ?? first});
  String code(String who, {bool original = false, String day = d}) =>
      asUser(who).calendar(who, month, original: original)[day]['code'];
}

void main() {
  late Store s;
  setUp(() async {
    s = Store();
    await s.act('manager', 'draft', {'day': d});
  });
  test('published only, one winner, approval and mutual rollback', () async {
    await expectLater(s.offer(), throwsStateError);
    await s.publish();
    expect(s.asUser('a').search(d, d, 'T'), ['b', 'c']);
    await s.offer(to: ['b', 'c']);
    await expectLater(s.offer(), throwsStateError);
    await s.reply('b', 'accept');
    expect(s.asUser('c').records.single['state'], 'cancelled');
    await expectLater(
      s.reply('c', 'accept', s.asUser('c').records.single['id']),
      throwsStateError,
    );
    expect(s.code('a'), 'M');
    await expectLater(s.reply('a', 'approve'), throwsStateError);
    await s.reply('manager', 'approve');
    expect(s.code('a'), 'T');
    expect(s.code('b'), 'M');
    expect(s.code('a', original: true), 'M');
    expect(s.asUser('a').calendar('a', month)[d]['site'], 'T4');
    await s.reply('b', 'undo');
    final undo = s.asUser('a').records.first['id'];
    await s.reply('a', 'accept', undo);
    await s.reply('manager', 'approve', undo);
    expect(s.code('a'), 'M');
    expect(s.code('b'), 'T');
    expect(s.asUser('a').records.last['state'], 'reverted');
  });
  test(
    'tenant, permissions, category, duration, notice and revalidation',
    () async {
      await s.publish();
      expect(() => s.asUser('foreign'), throwsStateError);
      expect(() => s.asUser('a').calendar('b', month), throwsStateError);
      await expectLater(s.offer(to: ['foreign']), throwsStateError);
      await expectLater(s.offer(to: ['e'], code: 'H'), throwsStateError);
      await s.act('manager', 'policy', {'differentHours': true});
      expect(s.asUser('a').search(d, d, 'H'), ['e']);
      await s.offer();
      await s.reply('b', 'accept');
      await s.act('manager', 'category', {'id': 'b', 'category': 'B'});
      await expectLater(s.reply('manager', 'approve'), throwsStateError);
      await s.act('manager', 'policy', {
        'categories': 'A/B',
        'crossSite': false,
      });
      await expectLater(s.reply('manager', 'approve'), throwsStateError);
      await s.act('manager', 'policy', {'crossSite': true, 'notice': 600});
      await expectLater(s.reply('manager', 'approve'), throwsStateError);
      await s.act('manager', 'policy', {'notice': 0});
      final pending = s.first;
      s.members['a']['active'] = false;
      expect(() => s.asUser('a'), throwsStateError);
      await expectLater(
        s.reply('manager', 'approve', pending),
        throwsStateError,
      );
      expect(s.code('b'), 'T');
    },
  );
  test('board, withdrawal, rejection and timeout', () async {
    await s.publish();
    await expectLater(s.offer(post: true), throwsStateError);
    await s.act('manager', 'policy', {'board': true});
    await s.offer(post: true);
    expect(s.asUser('b').board, hasLength(1));
    await s.reply('a', 'withdraw');
    await s.reply('c', 'reject', s.asUser('c').records.first['id']);
    await s.offer();
    s.now = s.now.add(const Duration(hours: 73));
    expect(s.asUser('a').records.first['state'], 'expired');
    await expectLater(
      s.reply('b', 'accept', s.asUser('b').records.first['id']),
      throwsStateError,
    );
  });
  test('only ordinary L, automatic, limits and overnight rest', () async {
    await s.act('manager', 'edit', {
      'day': '2028-05-07',
      'id': 'a',
      'code': 'N',
    });
    await s.publish();
    await s.act('manager', 'policy', {'automatic': true, 'monthly': 1});
    expect(s.asUser('a').search('2028-05-08', '2028-05-08', 'T'), isEmpty);
    expect(s.asUser('a').search('2028-05-12', '2028-05-12', 'T'), isEmpty);
    await s.offer(day: '2028-05-03', take: '2028-05-05');
    await s.reply('b', 'accept');
    expect(s.code('a', day: '2028-05-03'), 'L');
    expect(s.code('a', day: '2028-05-05'), 'T');
    await expectLater(s.offer(), throwsStateError);
  });

  test(
    'delegate can review only their own site and not their own exchange',
    () async {
      await s.publish();
      s.members['e']['rights'].add('validate');
      s.members['a']['rights'].add('validate');
      await s.offer(to: ['c']);
      await s.reply('c', 'accept');
      await expectLater(s.reply('a', 'approve'), throwsStateError);
      await s.reply('e', 'approve');
      await s.offer(day: '2028-05-08');
      final id = s.asUser('a').records.first['id'];
      await s.reply('b', 'accept', id);
      await expectLater(s.reply('e', 'approve', id), throwsStateError);
      await s.reply('manager', 'reject', id);
      expect(s.code('a', day: '2028-05-08'), 'M');
    },
  );
  test('night overlap and protected dates', () async {
    await s.act('manager', 'edit', {
      'day': '2028-05-07',
      'id': 'a',
      'code': 'N',
    });
    await s.act('manager', 'edit', {
      'day': '2028-05-08',
      'id': 'b',
      'code': 'E',
    });
    for (final code in protectedCodes) {
      await s.act('manager', 'edit', {
        'day': '2028-05-${20 + protectedCodes.indexOf(code)}',
        'id': 'a',
        'code': code,
      });
    }
    await s.publish();
    await expectLater(
      s.offer(day: '2028-05-08', code: 'E'),
      throwsA(isA<StateError>().having((e) => e.message, 'reason', 'overlap')),
    );
    for (final code in protectedCodes) {
      await expectLater(
        s.offer(day: '2028-05-${20 + protectedCodes.indexOf(code)}'),
        throwsA(
          isA<StateError>().having((e) => e.message, 'reason', 'protected'),
        ),
      );
    }
  });
  test('period limits and contracted hours rechecked before commit', () async {
    await s.publish();
    await s.act('manager', 'policy', {'automatic': true});
    await s.offer();
    await s.reply('b', 'accept');
    for (final period in ['weekly', 'monthly', 'annual']) {
      await s.act('manager', 'policy', {period: 1});
      await expectLater(
        s.offer(day: '2028-05-03', take: '2028-05-05'),
        throwsA(isA<StateError>().having((e) => e.message, 'reason', 'limit')),
      );
      await s.act('manager', 'policy', {period: 0});
    }
    await s.act('manager', 'policy', {'weekHours': 8});
    await expectLater(
      s.offer(day: '2028-05-03', take: '2028-05-05'),
      throwsA(isA<StateError>().having((e) => e.message, 'reason', 'hours')),
    );
  });
  test(
    'cross-month L exchange requires both published months and explicit opt-in',
    () async {
      await s.publish();
      const from = '2028-05-31', to = '2028-06-05';
      await expectLater(s.offer(day: from, take: to), throwsStateError);
      await s.act('manager', 'draft', {'day': to});
      await s.act('manager', 'publish', {'month': '2028-06'});
      await expectLater(
        s.offer(day: from, take: to),
        throwsA(isA<StateError>().having((e) => e.message, 'reason', 'month')),
      );
      await s.act('manager', 'policy', {'crossMonth': true, 'automatic': true});
      await s.offer(day: from, take: to);
      await s.reply('b', 'accept');
      expect(s.code('a', day: from), 'L');
      expect(s.asUser('a').calendar('a', '2028-06')[to]['code'], 'T');
      await s.reply('a', 'undo');
      final reversal = s.asUser('b').records.first['id'];
      await s.reply('b', 'accept', reversal);
      expect(s.code('a', day: from), 'M');
      expect(s.asUser('a').calendar('a', '2028-06')[to]['code'], 'L');
    },
  );
}
