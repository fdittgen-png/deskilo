// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 -- what every Demo business outside the organisation is made of, whichever it is: its row (the features of a
// space made today with its kind's profile on top, as the kind sheet applies it), its owner, and its customers without an
// account. The shop (#4365) and the studio (#3631) are made of it; a further business is one call each.
import '../../../features/workspace/domain/business_kind_proposal.dart';
import '../../../features/workspace/domain/member.dart';
import '../../../features/workspace/domain/workspace.dart';
import '../../../features/workspace/domain/workspace_feature.dart';
import '../../../features/workspace/domain/workspace_permission.dart';
import '../data/workspace_repository.dart';
import '../dataset/demo_cast.dart' show DemoPerson;

/// The row of a Demo business, named here so a business's seed needs no import of the workspace domain.
typedef DemoBusinessRow = Workspace;

/// Who a business is and where: its id, name, country, currency and clock, the code that invites to it, its address,
/// its colours, and, when it is registered, its VAT regime and legal id.
typedef DemoBusinessFacts = ({
  String id,
  String name,
  String country,
  String currency,
  String timezone,
  String invite,
  ({String street, String postalCode, String city}) address,
  Map<String, String> branding,
  ({String vatRegime, String legalId})? registered,
});

/// The business [facts] names, as its owner set it up with the kind's [profile]: a new space's features, the profile on
/// top (with the parents it needs), and the Overview it opens on.
DemoBusinessRow demoBusinessRow(DemoBusinessFacts facts, Map<String, bool> profile) {
  final fresh = defaultFeatureFlagsForNewWorkspace();
  final a = facts.address;
  final row = Workspace(
    id: facts.id,
    rolePermissions: everydayMatrix(),
    name: facts.name,
    countryCode: facts.country,
    currencyCode: facts.currency,
    timezone: facts.timezone,
    inviteCode: facts.invite,
    featureFlags: {
      ...fresh,
      ...proposalFor(profile: profile, raw: resolveEnabledFeatures(fresh), country: facts.country).flags,
      WorkspaceFeature.workspaceOverview.dbKey: true,
    },
    environment: 'prod',
    address: '${a.street}, ${a.postalCode} ${a.city}',
    street: a.street,
    postalCode: a.postalCode,
    city: a.city,
    branding: facts.branding,
  );
  return switch (facts.registered) {
    final r? => row.copyWith(vatRegime: r.vatRegime, legalId: r.legalId),
    null => row,
  };
}

/// [owner] owns the business [workspaceId] (ownership is the membership of THIS business), and each of [customers]
/// (id, name) is a member of it with no account: a space is never one person. [dates] says of a customer when they joined,
/// and when they left, null for whoever is here.
void seedDemoBusinessPeople(
  FakeWorkspaceRepository space,
  String workspaceId,
  DemoPerson owner,
  List<(String id, String name)> customers, {
  Map<String, ({DateTime joined, DateTime? left})> dates = const {},
}) {
  space
    ..myMember = Member(
      id: owner.memberId,
      workspaceId: workspaceId,
      userId: owner.userId,
      isAdmin: true,
      isOwner: true,
      status: MemberStatus.active,
      // nobody chose a plan here, and the business sells no places
      subscriptionPct: 0,
    )
    ..memberNames[owner.memberId] = owner.name
    ..memberEmails[owner.memberId] = owner.email;
  for (final (id, name) in customers) {
    space
      ..otherMembers.add(
        Member(
          id: id,
          workspaceId: workspaceId,
          userId: '',
          isAdmin: false,
          isOwner: false,
          status: dates[id]?.left == null ? MemberStatus.active : MemberStatus.exited,
          joinedAt: dates[id]?.joined,
          subscriptionPct: 0,
        ),
      )
      ..memberNames[id] = name;
    // kept as the server keeps the day a membership ended: it is read as "Was a member until …"
    if (dates[id]?.left case final left?) space.membersLeftOn[id] = left;
  }
}
