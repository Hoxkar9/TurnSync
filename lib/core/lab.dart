import 'dart:convert';
import 'exchange.dart';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';

const offlineLab = bool.fromEnvironment('TURNSYNC_LAB');
typedef RecordData = Map<String, dynamic>;

/// Single-device, synthetic test identities. Never accepts Firebase credentials.
class Lab {
  Lab(this._prefs, {DateTime Function()? clock})
    : _now = clock ?? DateTime.now {
    _data = jsonDecode(_prefs.getString(_key) ?? '{}') as RecordData;
  }
  static const _key = 'turnsync.lab.v1';
  static const permissions = [
    'team',
    'audit',
    'import',
    'roster',
    'swap',
    'validate',
  ];
  final SharedPreferences _prefs;
  final DateTime Function() _now;
  late RecordData _data;
  String? _session;
  bool _saving = false;
  bool get empty => _data.isEmpty;
  String _random(int n) {
    final random = Random.secure();
    return base64Url
        .encode(List.generate(n, (_) => random.nextInt(256)))
        .replaceAll('=', '');
  }

  void _require(bool ok, [String reason = 'denied']) {
    if (!ok) throw StateError(reason);
  }

  String _label(String v) {
    final name = v.trim();
    _require(
      name.isNotEmpty && name.length <= 50 && !name.contains('@'),
      'name',
    );
    return name;
  }

  String _alias(String v) {
    final id = v.trim().toLowerCase();
    _require(RegExp(r'^[a-z][a-z0-9._-]{2,23}$').hasMatch(id), 'alias');
    return id;
  }

  Future<String> _digest(String pass, String salt) async {
    final key =
        await Pbkdf2(
          macAlgorithm: Hmac.sha256(),
          iterations: 100000,
          bits: 256,
        ).deriveKey(
          secretKey: SecretKey(utf8.encode(pass)),
          nonce: utf8.encode(salt),
        );
    return base64Encode(await key.extractBytes());
  }

  Future<RecordData> _password(String pass) async {
    _require(
      pass.length >= 8 && pass.length <= 100 && !pass.startsWith('TS-'),
      'password',
    );
    final salt = _random(16);
    return {'hash': await _digest(pass, salt), 'salt': salt};
  }

  RecordData _table(String k) => _data[k] as RecordData;
  RecordData _row(String k, String id) {
    final item = _table(k)[id];
    _require(item != null);
    return item as RecordData;
  }

  RecordData get _me {
    _require(_session != null);
    final m = _row('users', _session!);
    _require(
      m['active'] == true &&
          (m['owner'] == true || _row('orgs', m['org'])['active'] == true),
    );
    return m;
  }

  String? get session => _session;
  bool get owner => _me['owner'] == true;
  bool get admin => _me['admin'] == true;
  bool _manages(String org) => owner || (admin && _me['org'] == org);
  bool can(String key) {
    if (owner || admin) return true;
    final m = _me;
    final role = _row('roles', m['role']);
    return role['site'] == m['site'] &&
        role['org'] == m['org'] &&
        role['rights'].contains(key);
  }

  List<RecordData> rows(String table) {
    _require(['orgs', 'sites', 'roles', 'users', 'events'].contains(table));
    final m = _me;
    final out = <RecordData>[];
    for (final item in _table(table).values.cast<RecordData>()) {
      final self = item['id'] == _session && table == 'users';
      if (!owner && !self) {
        if (item['org'] != m['org']) continue;
        if (!admin) {
          final scope = table == 'sites' ? item['id'] : item['site'];
          if (table != 'orgs' && scope != m['site']) continue;
          if (table == 'users' && (!can('team') || item['active'] != true)) {
            continue;
          }
          if (table == 'events' && !can('audit')) continue;
          if (table == 'roles' && item['id'] != m['role']) continue;
        }
      }
      out.add(
        {...item}
          ..remove('hash')
          ..remove('salt')
          ..remove('secret'),
      );
    }
    return jsonDecode(jsonEncode(out)).cast<RecordData>();
  }

  Future<T> _edit<T>(Future<T> Function() body) async {
    _require(!_saving);
    _saving = true;
    final previous = jsonEncode(_data);
    try {
      final result = await body();
      _require(await _prefs.setString(_key, jsonEncode(_data)), 'storage');
      return result;
    } catch (_) {
      _data = jsonDecode(previous);
      rethrow;
    } finally {
      _saving = false;
    }
  }

  void _log(String action, RecordData row, {String? actor}) {
    final id = _random(10);
    _table('events')[id] = {
      'id': id,
      'org': row['org'],
      'site': row['site'],
      'actor': actor ?? _session,
      'action': action,
      'name': row['name'],
      'at': _now().toIso8601String(),
    };
  }

  Future<void> start(String alias, String pass) async {
    final id = _alias(alias);
    await _edit(() async {
      _require(empty);
      final credentials = await _password(pass);
      _data = {
        'users': <String, dynamic>{
          id: <String, dynamic>{
            'id': id,
            'name': id,
            'owner': true,
            'active': true,
            ...credentials,
          },
        },
        'orgs': <String, dynamic>{},
        'sites': <String, dynamic>{},
        'roles': <String, dynamic>{},
        'events': <String, dynamic>{},
      };
      _log('start', _row('users', id), actor: id);
    });
    _session = id;
  }

  void exit() {
    _session = null;
  }

  Future<void> reset() async {
    _require(owner && !_saving);
    await _edit(() async {
      _data = {};
    });
    exit();
  }

  Future<void> login(String alias, String pass) async {
    _require(_session == null && !_saving);
    final id = alias.trim().toLowerCase();
    final m = _table('users')[id];
    _require(
      m != null &&
          m['hash'] != null &&
          m['hash'] == await _digest(pass, m['salt']),
      'login',
    );
    _require(
      m['active'] == true &&
          (m['owner'] == true || _row('orgs', m['org'])['active'] == true),
      'disabled',
    );
    _session = id;
  }

  Future<String> configure(
    String table,
    String name, {
    String? id,
    String? org,
    String? site,
    List<String> rights = const [],
  }) => _edit(() async {
    _require(['orgs', 'sites', 'roles'].contains(table));
    final key = id ?? _random(12);
    final previous = id == null ? null : _row(table, id);
    if (table == 'orgs') {
      _require(owner);
      org = key;
    } else {
      _require(org != null && _manages(org!));
      _row('orgs', org!);
    }
    if (table == 'roles') {
      _require(
        site != null &&
            _row('sites', site)['org'] == org &&
            rights.every(permissions.contains),
      );
    } else {
      _require(site == null);
    }
    _require(
      previous == null || (previous['org'] == org && previous['site'] == site),
    );
    final label = _label(name);
    _require(
      !_table(table).values.any(
        (x) =>
            x['id'] != key &&
            (table == 'orgs' || x['org'] == org) &&
            x['site'] == site &&
            x['name'].toLowerCase() == label.toLowerCase(),
      ),
      'duplicate',
    );
    final row = {
      'id': key,
      'org': org,
      'site': site,
      'name': label,
      'rights': [...rights],
      'active': previous?['active'] ?? true,
    };
    _table(table)[key] = row;
    _log(table, row);
    return key;
  });
  void _checkRole(String org, String site, String role) {
    final r = _row('roles', role);
    _require(
      r['site'] == site && r['org'] == org && _row('sites', site)['org'] == org,
    );
  }

  Future<String> invite(
    String alias,
    String org, {
    String? site,
    String? role,
    bool manager = false,
  }) => _edit(() async {
    _require(_manages(org) && _row('orgs', org)['active'] == true);
    if (manager) {
      _require(owner && site == null && role == null);
    } else {
      _require(site != null && role != null);
      _checkRole(org, site!, role!);
    }
    final id = _alias(alias);
    _require(!_table('users').containsKey(id), 'duplicate');
    _table('users')[id] = {
      'id': id,
      'name': id,
      'admin': manager,
      'site': site,
      'org': org,
      'role': role,
      'active': false,
      'pending': true,
    };
    return _issue(_row('users', id));
  });
  RecordData _target(String id) {
    final m = _row('users', id);
    _require(
      id != _session &&
          m['owner'] != true &&
          _manages(m['org']) &&
          (owner || m['admin'] != true),
    );
    return m;
  }

  Future<String> _issue(RecordData m) async {
    final code = 'TS-${_random(9)}';
    m['secret'] = base64Encode((await Sha256().hash(utf8.encode(code))).bytes);
    m['expires'] = _now().add(const Duration(hours: 24)).millisecondsSinceEpoch;
    _log('invite', m);
    return code;
  }

  Future<String> renew(String id) => _edit(() async {
    final m = _target(id);
    _require(m['pending'] == true);
    return _issue(m);
  });
  Future<void> activate(String alias, String code, String pass) =>
      _edit(() async {
        _require(_session == null);
        final id = _alias(alias);
        final m = _table('users')[id];
        _require(
          m != null &&
              m['pending'] == true &&
              m['secret'] != null &&
              m['expires'] > _now().millisecondsSinceEpoch &&
              _row('orgs', m['org'])['active'] == true &&
              m['secret'] ==
                  base64Encode(
                    (await Sha256().hash(utf8.encode(code.trim()))).bytes,
                  ),
          'invite',
        );
        m.addAll(await _password(pass));
        m.remove('secret');
        m.remove('expires');
        m['active'] = true;
        m['pending'] = false;
        _log('activate', m, actor: id);
      });
  Future<void> toggle(String id, {bool company = false}) => _edit(() async {
    if (company) _require(owner);
    final m = company ? _row('orgs', id) : _target(id);
    if (m['pending'] == true) {
      m.remove('secret');
      m.remove('expires');
      _log('cancel', m);
    } else {
      m['active'] = !m['active'];
      _log(m['active'] ? 'enable' : 'disable', m);
    }
  });
  Future<void> assign(String id, String role) => _edit(() async {
    final m = _target(id);
    _require(m['admin'] != true);
    _checkRole(m['org'], m['site'], role);
    m['role'] = role;
    _log('assign', m);
  });

  String siteLabel(String org, String id) {
    _require(_manages(org) || _me['org'] == org);
    final site = _row('sites', id);
    _require(site['org'] == org);
    return site['name'];
  }

  Exchange exchange(String org) {
    _require(
      _row('orgs', org)['active'] == true &&
          (_manages(org) || _me['org'] == org),
    );
    final people = <String, dynamic>{};
    for (final m in _table('users').values) {
      if (m['org'] != org && !(owner && m['id'] == _session)) continue;
      final manager = m['owner'] == true || m['admin'] == true;
      final r = manager ? null : _row('roles', m['role']);
      people[m['id']] = {
        'org': org,
        'site': m['site'],
        'admin': manager,
        'active': m['active'],
        'rights': r != null && r['org'] == org && r['site'] == m['site']
            ? r['rights']
            : [],
      };
    }
    return Exchange(
      company: org,
      actor: _session!,
      people: people,
      now: _now(),
      state: _data['exchanges']?[org] ?? <String, dynamic>{},
    );
  }

  Future<void> trade(String org, ExchangeCommand command) =>
      command.submit(_LabTransactions(this), org);
}

class _LabTransactions implements ExchangeStore {
  final Lab lab;
  _LabTransactions(this.lab);
  @override
  Future<void> transaction(
    String company,
    TradeData Function(Exchange current) reduce,
  ) => lab._edit(() async {
    lab._require(
      lab._prefs.getString(Lab._key) == jsonEncode(lab._data),
      'stale',
    );
    final current = lab.exchange(company);
    final next = reduce(current);
    (lab._data['exchanges'] ??= <String, dynamic>{})[company] = next;
  });
}
