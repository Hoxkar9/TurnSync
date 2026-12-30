enum Permission { viewRoster, requestSwap, manageTeam }

typedef Workplace = ({String id, String companyId, String name});
typedef Category = ({String id, String companyId, String code});
typedef Company = ({String id, String name});

class Membership {
  final Company company;
  final String worker;
  final Workplace site;
  final Category category;
  final Set<Permission> permissions;

  Membership(
    this.company,
    this.site,
    this.category,
    Set<Permission> grants, {
    this.worker = "",
  }) : permissions = Set.unmodifiable(grants) {
    if (company.id != site.companyId || company.id != category.companyId) {
      throw ArgumentError('Mismatched company');
    }
  }

  bool allows(Workplace target, Permission permission) =>
      target.companyId == company.id &&
      target.id == site.id &&
      permissions.contains(permission);
}

abstract interface class Directory {
  Future<List<Membership>> memberships(String userId);
}
