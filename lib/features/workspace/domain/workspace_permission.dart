// SPDX-License-Identifier: AGPL-3.0-or-later
import 'member.dart';
import 'workspace.dart';
import 'workspace_feature.dart';

/// #513 — the central permission catalog. One list, mirrored by the
/// server's `has_permission`/`set_role_permissions` catalog: adding a
/// permission means adding it HERE, in the SQL catalog, and nowhere
/// else — every gate then consults the same matrix.
enum WorkspacePermission {
  /// Edit the role→permission matrix itself.
  manageRoles,

  /// Invite, pause, exit members; change their subscriptions.
  manageMembers,

  /// Configure the validation policies (§6).
  manageValidation,

  /// Edit workspace settings (identity, booking rules, features…).
  workspaceSettings,

  /// Issue invoices, match payments, send reminders — the invoicing
  /// delegation that used to be the adminInvoicing feature flag alone.
  issueInvoices,

  /// Read the workspace-wide finances (ledger, invoicing hub).
  viewFinances,

  /// Manage the document library links.
  manageDocuments,

  /// Manage services, packages, fee bands.
  manageServices,

  /// Approve expense submissions.
  approveExpenses,

  /// #749 — read a member's commercial agreement (their deal).
  viewNegotiations,

  /// #749 — propose or change a member's commercial agreement.
  manageNegotiations,

  /// #881 — request a change of a member's payment conditions (the
  /// change itself goes through validation).
  paymentTermsEdit,

  // #982 — what "is admin" and "is owner" guarded, as permissions.

  /// Sites, level assignment, other members' home site — and, since
  /// #2137, editing the floor plan (levels, offices, desks, seats, plan
  /// images and their files).
  manageSites,

  /// Fee bands, VAT rates, number sequences, billing and reminder rules.
  manageBilling,

  /// Book for others, cancel, check in and out, block seats, everyone's
  /// calendar.
  manageReservations,

  /// Kiosk assignment, badges.
  operateKiosk,

  /// Accounting exports, the archive bundle, Excel, the configuration
  /// export.
  exportData,

  /// Templates, texts, layouts of the documents.
  designDocuments,

  /// E-mails, managed identities, postal data of members.
  viewPersonalData,

  /// Payment providers, e-invoice credentials, the WhatsApp channel.
  manageIntegrations,

  /// Features, environment, workspace code, imports, reset.
  manageConfiguration,

  /// #989 — push configuration and master data from the dev to the
  /// prod of a pair. Implies [deployToDev] (server and client alike).
  deployToProd,

  /// #989 — refresh the dev of a pair from its prod.
  deployToDev,

  /// #989 — enter the production side of a pair at all.
  accessProd,

  /// #1921 — read the workspace's aggregated operational KPIs (seat
  /// utilisation). No people, no money, no export: finance and personal
  /// figures keep needing their own permissions.
  viewAnalytics,

  /// The everyday features are permissions too: a member holds only what a
  /// role gives them, so a treasurer who was never given the messenger has
  /// no messages. These six are the member's own side of the app.

  /// The messenger: conversations, the alerts feed, notifications.
  useMessages,

  /// The Reserve hub and the plan: booking, one's own reservations,
  /// checking in and out.
  makeReservations,

  /// The calendar.
  viewCalendar,

  /// The member directory.
  viewDirectory,

  /// One's own money: the account, statement and invoices.
  viewMyMoney,

  /// The documents shared with the member.
  viewDocuments,

  /// #2573 — capture and link the workspace's supplier bills (purchase
  /// documents). Approving an expense stays approveExpenses; reading the
  /// workspace's finances stays viewFinances. Nobody but an owner and the
  /// co-owners holds it until a role is given it.
  managePurchases,

  /// #2574 — record the cash paid out to a member for an approved claim, and
  /// reverse it. Never implied by approving an expense (approveExpenses) and
  /// not an admin default; the person owed cannot record their own payment.
  recordOutgoingPayments,

  /// #2569 — record the premises lease the space holds as tenant: its terms,
  /// their history and its termination. Not an admin default; reading the
  /// finances stays viewFinances.
  manageLease,

  /// #3278 — handle the members' personal data: decide their rights requests
  /// (access, correction, deletion) and be told of a privacy incident. The
  /// founding owner and every owner hold it; a co-owner by default. Not an
  /// admin default: the "Personal Data Admin" role (or the matrix) gives it.
  managePrivacy,

  /// #3824 — read the stock: what is where, its lots and its movements.
  /// Not an admin default.
  viewStock,

  /// #3824 — move goods: in, between places and out (the move command).
  /// Not an admin default.
  manageStock,

  /// #3824 — approve the adjustment a count proposes (its screens come with
  /// stock S7). Not an admin default.
  approveStockAdjustments,

  /// #4164 — create and edit the business's billing customers (the people and
  /// businesses it invoices, with or without an account): their billed name,
  /// postal identity, tax identifiers and delivery contact. Not an admin
  /// default: it is given by the owner, a role or the matrix.
  manageBillingCustomers,

  /// #4295 — count the stock a cycle count task names, blind: the task reader and
  /// the line count, and nothing of what the ledger holds. It does not imply
  /// `manageStock`. Not an admin default.
  countStock,

  /// #4448 — lay out the tills: build, publish, copy and reset a till's layout of keys, pages and tools. Cashiers use the
  /// published layout without it. An admin default.
  configureTill,

  /// #4476 — sell a till line at a price other than the item's, with a reason the receipt keeps. Without it a till line
  /// is sold at the item's price. An admin default.
  overrideTillPrice,

  /// #4575 — approve a till line's discount above the business's limit: at the till with their PIN for another cashier,
  /// or by giving it themselves. The line keeps who approved it. An admin default.
  approveCounterDiscounts,

  /// #3635 — read a session's roster and the sessions of a day: who is booked, who came. An admin default; linking a
  /// practitioner to an account grants nothing.
  viewRoster,

  /// #3635 — check a person in to a session and mark who did not come, before the attendance closes. An admin default.
  checkInSessions,

  /// #4182 — read a customer's client record within its scope: around one's own appointments with the customer, or by
  /// an explicit assignment. Never an admin default; billing, rosters and finances grant nothing of it.
  readClientRecords,

  /// #4182 — write notes in a customer's client record within the same scope. Never an admin default.
  writeClientRecords,

  /// #4182 — record a customer's consent given on paper or by e-mail, or its withdrawal. Never an admin default.
  recordClientConsent,

  /// #4182 — administer the client records: every record, the assignments, the record policy and its holds. Never an
  /// admin default.
  administerClientRecords,

  /// #4356 — a practitioner books an appointment for a client with themselves as the practitioner, and finds their
  /// clients by name. Not an admin default: whoever books for any practitioner already holds manageReservations.
  bookOwnAppointments,

  /// A practitioner reserves a room for themselves, for the business's sessions or their own work, and cancels their own
  /// reservation. Not an admin default: whoever manages the services reserves for anyone and cancels any.
  reserveRooms,

  /// The list of who read a client's record: who, when, on what ground and which revisions. It opens that list and
  /// nothing else, no record and no note. Never an admin default, and not held by whoever administers the records.
  auditClientRecords,

  /// Reads the terms of everybody employed, with the amounts, and whether a bank account is given, never the account.
  /// Not an admin default: the owner's side holds it.
  viewPay,

  /// States, corrects and ends the terms of everybody employed, and reads and states their bank accounts. Not an admin
  /// default: the owner's side holds it.
  managePay,

  /// Records the member's own time on the projects whose team names them, and nothing else of a project. An everyday
  /// right of the members, given like the others of that group.
  recordProjectTime;

  /// The wire name — identical to the Dart name, pinned by test.
  String get wireName => name;
}

/// The role rows of the matrix. OWNER is not part of the stored map —
/// owners always hold everything.
enum PermissionRole { owner, coOwner, admin, member }

extension PermissionRoleWire on PermissionRole {
  String get wireName => switch (this) {
        PermissionRole.owner => 'owner',
        PermissionRole.coOwner => 'co_owner',
        PermissionRole.admin => 'admin',
        PermissionRole.member => 'member',
      };
}

/// The usual rights of [role]: what it holds while the workspace stored
/// nothing for it, and what the first switch of one right starts from.
/// The server's list is `role_default_permissions`; a test holds the two
/// equal.
Set<WorkspacePermission> defaultPermissionsFor(PermissionRole role) =>
    switch (role) {
      PermissionRole.owner => WorkspacePermission.values.toSet(),
      // "Co-owner can have less" — the DEFAULT is everything; the
      // owner removes what they want.
      PermissionRole.coOwner => WorkspacePermission.values.toSet(),
      PermissionRole.admin => {
          WorkspacePermission.manageMembers,
          WorkspacePermission.manageDocuments,
          WorkspacePermission.manageServices,
          WorkspacePermission.approveExpenses,
          WorkspacePermission.viewFinances,
          WorkspacePermission.viewNegotiations,
          WorkspacePermission.manageNegotiations,
          WorkspacePermission.paymentTermsEdit,
          // #982 — what admins could always do, now as permissions.
          WorkspacePermission.manageSites,
          WorkspacePermission.manageReservations,
          WorkspacePermission.operateKiosk,
          WorkspacePermission.exportData,
          WorkspacePermission.viewPersonalData,
          // #989 — an admin refreshes the dev and enters the prod.
          WorkspacePermission.deployToDev,
          WorkspacePermission.accessProd,
          // #1921 — admins already read capacity through
          // manageReservations; the narrower right keeps that.
          WorkspacePermission.viewAnalytics,
          // #4448 — admins lay out the tills.
          WorkspacePermission.configureTill,
          // #4476 — admins change a price at the till, with a reason.
          WorkspacePermission.overrideTillPrice,
          // #4575 — admins approve a discount above the limit at the till.
          WorkspacePermission.approveCounterDiscounts,
          // #3635 — admins read the rosters and check people in.
          WorkspacePermission.viewRoster,
          WorkspacePermission.checkInSessions,
        },
      PermissionRole.member => <WorkspacePermission>{},
    };

/// The one role that names [member] on a screen: the highest of those they
/// have. What they may do comes from all of them, [permissionRolesOf].
PermissionRole permissionRoleOf(Member member) =>
    permissionRolesOf(member).first;

/// Every role row of the matrix [member] draws rights from, the highest
/// first, as `has_permission_raw` reads them: an active co-owner who is also
/// an administrator has the rights of both, and the member row counts only
/// for whoever has no other. An owner has every right, so no row adds to it.
List<PermissionRole> permissionRolesOf(Member member) {
  if (member.isOwner) return const [PermissionRole.owner];
  final roles = [
    if (member.coOwner == CoOwnerStatus.active) PermissionRole.coOwner,
    if (member.isAdmin) PermissionRole.admin,
  ];
  return roles.isEmpty ? const [PermissionRole.member] : roles;
}

/// The permissions [role] holds under [workspace]'s stored matrix —
/// stored row wins, defaults otherwise. Mirrors `has_permission`.
Set<WorkspacePermission> permissionsForRole(
  PermissionRole role,
  Workspace? workspace,
) {
  if (role == PermissionRole.owner) return WorkspacePermission.values.toSet();
  final stored = workspace?.rolePermissions[role.wireName];
  var granted = stored is List
      ? {
          for (final name in stored)
            for (final p in WorkspacePermission.values)
              if (p.wireName == name) p,
        }
      : defaultPermissionsFor(role);
  // Legacy compatibility: the adminInvoicing feature flag keeps
  // granting invoicing to admins, exactly like the server helper — and,
  // like it since 0227 (#1333), only while the flag is EFFECTIVE: stored
  // on under Invoicing switched off grants nothing.
  if (role == PermissionRole.admin &&
      workspace != null &&
      effectiveFeatures(resolveEnabledFeatures(workspace.featureFlags))
          .contains(WorkspaceFeature.adminInvoicing)) {
    granted = {...granted, WorkspacePermission.issueInvoices};
  }
  return withImpliedRights(granted);
}

/// [granted] with the rights another right brings along: whoever deploys to
/// production may deploy to development, as `has_permission` answers.
Set<WorkspacePermission> withImpliedRights(Set<WorkspacePermission> granted) =>
    granted.contains(WorkspacePermission.deployToProd)
        ? {...granted, WorkspacePermission.deployToDev}
        : granted;

/// The rights that read the business's customers, each alone: the server shows their records to whoever holds one.
const customerReadingRights = {
  WorkspacePermission.manageBillingCustomers,
  WorkspacePermission.issueInvoices,
  WorkspacePermission.viewFinances,
};

/// The effective permissions of [member] — the single client-side
/// entry point (myPermissionsProvider wraps it).
///
/// [custom] is what the workspace's own roles grant this member (#1287).
/// It is ADDITIVE and never subtracts, so a member keeps everything their
/// base role holds; and it counts only while `customRoles` is effective,
/// which is what `has_permission_raw` does on the server. Switching the
/// feature off therefore withdraws the grants here and there together.
Set<WorkspacePermission> effectivePermissions(
  Member? member,
  Workspace? workspace, {
  Set<WorkspacePermission> custom = const {},
}) {
  if (member == null || member.status != MemberStatus.active) {
    return const {};
  }
  final base = {
    for (final role in permissionRolesOf(member))
      ...permissionsForRole(role, workspace),
  };
  if (custom.isEmpty || workspace == null) return base;
  final features = effectiveFeatures(
    resolveEnabledFeatures(workspace.featureFlags),
  );
  if (!features.contains(WorkspaceFeature.customRoles)) return base;
  return withImpliedRights({...base, ...custom});
}

/// #1598 — whether this member meets **My account** where the workspace
/// gear used to be.
///
/// The question is asked of the EFFECTIVE permission set and of nothing
/// else: every administration a role can hold is a [WorkspacePermission],
/// custom roles grant theirs additively into that same set, and an owner
/// holds all of them — so an empty set is the one honest definition of a
/// member who administers nothing. An `isOwner` shortcut would keep the
/// gear from a co-owner who was delegated nothing and take it from a
/// custom role that was delegated everything.
///
/// It decides a NAME and an ICON, never an access: the entry opens the
/// same `/settings`, which has always shown a member only the tiles their
/// permissions earn, and every administrative route keeps its own guard.
bool showsMemberAccountMenu({
  required Set<WorkspaceFeature> features,
  required Set<WorkspacePermission> permissions,
}) =>
    features.contains(WorkspaceFeature.memberAccountMenu) &&
    // The everyday permissions are the member's own side of the app; only
    // an administration permission makes it Settings.
    holdsOnlyEverydayPermissions(permissions);

/// Whether [permissions] are the member's own side of the app at most —
/// no administration of any kind (#1598; #2414 reads it for the default
/// navigation).
bool holdsOnlyEverydayPermissions(Set<WorkspacePermission> permissions) =>
    !permissions.any((p) => !_everydayPermissionNames.contains(p.wireName));

/// The everyday permissions, as the matrix stores them.
const _everydayPermissionNames = [
  'useMessages',
  'makeReservations',
  'viewCalendar',
  'viewDirectory',
  'viewMyMoney',
  'viewDocuments',
  'recordProjectTime',
];

/// A matrix that gives members and administrators the everyday features
/// explicitly — what the demonstration workspace and the test fixture start
/// from. A real workspace starts with nothing: its owner grants them.
Map<String, dynamic> everydayMatrix() => {
      'member': [..._everydayPermissionNames],
      'admin': [
        for (final p in defaultPermissionsFor(PermissionRole.admin)) p.wireName,
        ..._everydayPermissionNames,
      ],
    };

/// #2577 -- who reaches the accounting page (`/money/accounting`), any one
/// of these: one set for the route, the drawer entry and the Money tab's
/// tile, so no door shows a page its route refuses and no route admits a
/// person the menu hides it from. Each door on the page keeps its own gate.
const Set<WorkspacePermission> accountingPageRights = {
  WorkspacePermission.viewFinances,
  WorkspacePermission.manageBilling,
  WorkspacePermission.issueInvoices,
  WorkspacePermission.exportData,
  WorkspacePermission.workspaceSettings,
  WorkspacePermission.manageIntegrations,
};

/// #3282 — where "Configure workspace" leads [permissions]: the guide (its
/// overview, tasks and advanced settings) for whoever may configure, as its
/// routes require; else the deepest page the reader may open — the
/// workspace's settings, the switches, the plan. Null: nothing to configure.
String? configureWorkspaceRoute({
  required Set<WorkspacePermission> permissions,
  required Set<WorkspaceFeature> features,
  required bool setupOpen,
}) {
  bool may(WorkspacePermission p) => permissions.contains(p);
  if (setupOpen && may(WorkspacePermission.manageConfiguration)) {
    return '/setup';
  }
  if (may(WorkspacePermission.workspaceSettings)) return '/workspace-settings';
  if (may(WorkspacePermission.manageConfiguration)) return '/features';
  if (features.contains(WorkspaceFeature.placeBooking) &&
      may(WorkspacePermission.manageSites)) {
    return '/editor';
  }
  return null;
}

/// #4182 -- whether the client records are offered at all: the feature on and one of their rights held. The server
/// still decides, customer by customer, whether the page is open.
bool clientRecordsShown({required bool featureOn, required Set<WorkspacePermission> held}) =>
    featureOn && (clientRecordsReadable(held) || held.contains(WorkspacePermission.auditClientRecords));

/// Whether the rights [held] open something of a client's record itself: its records or its consents. The right to see
/// who read opens neither.
bool clientRecordsReadable(Set<WorkspacePermission> held) =>
    held.contains(WorkspacePermission.readClientRecords) ||
    held.contains(WorkspacePermission.administerClientRecords) ||
    held.contains(WorkspacePermission.recordClientConsent);
