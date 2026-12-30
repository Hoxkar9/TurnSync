import '../core/organization.dart';

class DemoDirectory implements Directory {
  const DemoDirectory();

  @override
  Future<List<Membership>> memberships(String userId) async {
    if (userId != 'demo') return [];
    return [
      Membership(
        (id: 'a', name: 'Órbita'),
        (id: '01', companyId: 'a', name: 'Atlas'),
        (id: '1', companyId: 'a', code: 'OP-1'),
        {Permission.viewRoster, Permission.requestSwap},
      ),
      Membership(
        (id: 'b', name: 'Zenit'),
        (id: '01', companyId: 'b', name: 'Nova'),
        (id: '2', companyId: 'b', code: 'SUP-2'),
        {Permission.viewRoster, Permission.manageTeam},
      ),
    ];
  }
}
