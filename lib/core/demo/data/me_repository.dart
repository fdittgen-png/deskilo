// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1823 — the account layer in memory, for the suite and for Demo.
//
// Visibility is modelled with the rule the server applies (#1822), so a
// test can change a field as one account and read it back as another:
// an audience of "my spaces" is met when the two accounts share a space,
// "chosen spaces" when they share one of the chosen ones, "signed in"
// always, "nobody" never.
import 'package:deskilo/core/demo/data/me/demo_me_domain.dart';
import 'package:deskilo/features/me/domain/account_favorite.dart';
import 'package:deskilo/features/me/domain/linked_me_repository.dart';
import 'package:deskilo/features/me/domain/me_repository.dart';
import 'package:deskilo/features/me/domain/my_spaces.dart';
import 'package:deskilo/features/me/domain/personal_export.dart';
import 'package:deskilo/features/me/domain/public_person.dart';
import 'package:deskilo/features/me/domain/visibility.dart';
import 'package:deskilo/features/me/domain/visibility_write.dart';
import 'package:deskilo/features/me/domain/workspace_access_repository.dart';

/// One account's public facts, before any audience is applied.
class FakeAccount {
  FakeAccount({
    required this.name,
    this.profession = '',
    this.bio = '',
    this.whatsapp = '',
    this.email = '',
    this.presence = '',
    this.spaces = const {},
  });

  final String name, whatsapp, email, presence;
  String profession, bio;

  /// The spaces this account is an active member of.
  final Set<String> spaces;
  MyVisibility visibility = MyVisibility.defaults;
}

/// The installation id the fake personal home answers with.
const _fakeHomeInstallationId = '00000000-0000-4000-8000-0000000000e1';

/// #2563 — also the [WorkspaceAccessRepository]: one in-memory account.
/// #2558 — the personal home names chosen spaces by network reference
/// (`<home>:<local id>`); C2 — its writer is the checked one: it compares
/// the saved field with the expected one and adds only spaces the account
/// is related to now, as `set_visibility_if_unchanged_network_v1` does.
class FakeMeRepository implements MeRepository, WorkspaceAccessRepository {
  FakeMeRepository({
    String Function()? currentUser,
    Map<String, FakeAccount>? accounts,
    this.homeInstallationId = _fakeHomeInstallationId,
    Map<String, String>? spaceLabels,
  })  : _currentUser = currentUser ?? (() => 'user-1'),
        spaceLabels = spaceLabels ?? {},
        accounts = accounts ??
            {
              'user-1': FakeAccount(
                name: 'Test User',
                profession: 'Designer',
                email: 'test@example.com',
                spaces: {'ws-1'},
              ),
            };

  final String Function() _currentUser;
  final Map<String, FakeAccount> accounts;

  /// Spaces left through [leaveSpace], in call order.
  final List<String> left = [];

  /// When set, [leaveSpace] and [setVisibilityIfUnchanged] throw it.
  Exception? failure;

  /// #2558 C2 — when set, [setVisibilityIfUnchanged] saves and then loses
  /// its reply: it throws [VisibilityReplyLost] with this cause.
  Exception? replyLost;

  /// #2558 C2 — runs after a checked write is saved, before its reply:
  /// another device's change, or the account switching meanwhile.
  void Function()? onWrite;

  /// How many checked writes reached the home.
  int visibilityWrites = 0;

  /// #2558 — when set, [myVisibility] throws it: the personal home cannot
  /// read the saved settings. Clearing it lets a retry succeed.
  Exception? readFailure;

  /// How many times [myVisibility] was asked.
  int visibilityReads = 0;

  FakeAccount get _me => accounts.putIfAbsent(
      _currentUser(), () => FakeAccount(name: _currentUser()));

  /// The installation this personal home is.
  final String homeInstallationId;

  /// The names of this home's spaces, by local id; a space of my account
  /// that has none here is listed unnamed.
  final Map<String, String> spaceLabels;

  /// The network reference of the local space [localId] of this home.
  String refOf(String localId) => '$homeInstallationId:$localId';

  /// What [myWorkspaceRefs] answers; when [refsFailure] is set it throws.
  /// Null derives it: every space of my account and of [spaceLabels], hosted
  /// here, active, read locally.
  PersonalWorkspaceRefs? workspaceRefs;

  /// What my account is related to now, read at each call, where [workspaceRefs] does not say it; null derives it as
  /// above.
  List<PersonalWorkspaceRef> Function()? relations;
  Exception? refsFailure;

  /// How many times [myWorkspaceRefs] was asked.
  int refsReads = 0;

  @override
  Future<PersonalWorkspaceRefs> myWorkspaceRefs() async {
    refsReads++;
    if (refsFailure != null) throw refsFailure!;
    return _refs();
  }

  /// #2554 — the favourites written through [setAccountFavorite], by
  /// network reference; a reference not written keeps what it says. A
  /// space is marked only when [myWorkspaceRefs] names it, as the home
  /// marks only a space the person is related to.
  final Map<String, bool> accountFavorites = {};

  /// When set, [setAccountFavorite] throws it and keeps nothing.
  Exception? favoriteFailure;

  /// How many favourite writes reached the home.
  int favoriteWrites = 0;

  @override
  Future<bool> setAccountFavorite(String networkId, {required bool on}) async {
    favoriteWrites++;
    if (favoriteFailure != null) throw favoriteFailure!;
    final known = _named().refs.any((r) => r.networkId == networkId);
    if (!known && !(accountFavorites[networkId] == true && !on)) {
      throw const AccountFavoriteRefused(
          AccountFavoriteRefusal.noRelationship);
    }
    accountFavorites[networkId] = on;
    return on;
  }

  PersonalWorkspaceRefs _refs() {
    final named = _named();
    return PersonalWorkspaceRefs(
      homeInstallationId: named.homeInstallationId,
      refs: [
        for (final r in named.refs)
          PersonalWorkspaceRef(
            networkId: r.networkId,
            hostedHere: r.hostedHere,
            freshness: r.freshness,
            label: r.label,
            status: r.status,
            isDefault: r.isDefault,
            isFavorite: accountFavorites[r.networkId] ?? r.isFavorite,
            audienceFields: r.audienceFields,
          ),
      ],
      billingSources: billingSources?.call() ?? named.billingSources,
    );
  }

  /// The accesses to invoices that stand, read at each call; null keeps what [workspaceRefs] names.
  List<BillingAccessSource> Function()? billingSources;

  PersonalWorkspaceRefs _named() =>
      workspaceRefs ??
        PersonalWorkspaceRefs(
          homeInstallationId: homeInstallationId,
          refs: relations?.call() ??
              [
                for (final id in ({..._me.spaces, ...spaceLabels.keys}.toList()
                  ..sort()))
                  PersonalWorkspaceRef(
                    networkId: refOf(id),
                    hostedHere: true,
                    freshness: RefFreshness.local,
                    status: RefStatus.active,
                    label: spaceLabels[id],
                  ),
              ],
        );

  /// #2557 C2 — what [exportMyPersonalData] answers, decoded as the home's
  /// answer would be; when [exportFailure] is set it throws. How many times
  /// it was asked is [exportReads].
  Map<String, Object?> personalExport = {
    'format': personalExportFormat,
    'version': personalExportVersion,
    'exported_at': '2026-01-15T09:00:00Z',
    'profile': {'id': 'user-1', 'full_name': 'Test User'},
    'account_conversations': const [],
    'account_messages': const [],
    'account_group_messages': const [],
    'workspace_refs': const [],
  };
  Exception? exportFailure;
  int exportReads = 0;

  @override
  Future<PersonalExport> exportMyPersonalData() async {
    exportReads++;
    if (exportFailure != null) throw exportFailure!;
    return PersonalExport.decode(personalExport);
  }

  @override
  Future<void> leaveSpace(String workspaceId) async {
    if (failure != null) throw failure!;
    left.add(workspaceId);
    onLeave?.call(workspaceId);
  }

  /// Told of each space left: the Demo keeps it for the person it is looked through.
  void Function(String workspaceId)? onLeave;

  /// The businesses that know my account, with what each holds and without the parts of the profile, which
  /// [businessCapacities] works out. Null derives them: a membership in every space of my account.
  List<KnowingBusiness> Function()? knowingBusinesses;

  /// When set, [businessCapacities] throws it. Clearing it lets a retry succeed.
  Exception? businessesFailure;

  /// How many times [businessCapacities] was asked.
  int businessesReads = 0;

  /// The businesses that know me, each with the parts the saved choices let reach it. As on the server, only a
  /// membership that holds lets a business read the profile, and a request only the name and photo. A business of
  /// [knowingBusinesses] that names its parts itself keeps them.
  @override
  Future<List<KnowingBusiness>> businessCapacities() async {
    businessesReads++;
    if (businessesFailure != null) throw businessesFailure!;
    final known =
        knowingBusinesses?.call() ??
        [
          for (final id in _me.spaces)
            KnowingBusiness(
              workspaceId: id,
              name: spaceLabels[id],
              capacities: const [
                BusinessCapacity(
                  BusinessCapacityKind.member,
                  BusinessCapacityState.holds,
                ),
              ],
            ),
        ];
    return [
      for (final b in known)
        KnowingBusiness(
          workspaceId: b.workspaceId,
          name: b.name,
          testSide: b.testSide,
          capacities: b.capacities,
          parts: b.parts.isEmpty ? _partsReaching(b) : b.parts,
        ),
    ];
  }

  /// The parts of my profile that reach [business] (see [businessCapacities]).
  List<VisibilityField> _partsReaching(KnowingBusiness business) {
    bool holds(BusinessCapacityKind kind) => business.capacities.any(
      (c) => c.kind == kind && c.state == BusinessCapacityState.holds,
    );
    final here = {business.workspaceId};
    if (holds(BusinessCapacityKind.member)) {
      return [
        for (final field in VisibilityField.values)
          if (field == VisibilityField.identity ||
              // the busy times reach a business for its practitioner, never for a member alone
              (field != VisibilityField.busyTimes ||
                      holds(BusinessCapacityKind.practitioner)) &&
                  _meets(_me.visibility.of(field), here, here, signedIn: true))
            field,
      ];
    }
    return [
      if (holds(BusinessCapacityKind.request)) VisibilityField.identity,
    ];
  }

  @override
  Future<MyVisibility> myVisibility() async {
    visibilityReads++;
    if (readFailure != null) throw readFailure!;
    return _me.visibility
        .withAbout(_me.profession, _me.bio)
        .withHome(homeInstallationId);
  }

  @override
  Future<void> setAbout(String profession, String bio) async {
    if (failure != null) throw failure!;
    _me
      ..profession = profession
      ..bio = bio;
  }

  @override
  Future<MyVisibility> setVisibilityIfUnchanged(
    VisibilityField field,
    FieldAudience audience, {
    required FieldAudience expected,
  }) async {
    if (failure != null) throw failure!;
    // 0392 — the server's cap, mirrored.
    if (!field.allowedAudiences.contains(audience.audience)) {
      throw ArgumentError('this field never goes beyond your spaces');
    }
    if (audience.incomplete) throw ArgumentError('choose at least one space');
    if (!audience.workspaces.every(FieldAudience.isNetworkRef)) {
      throw ArgumentError('malformed workspace reference');
    }
    final saved = _me.visibility.of(field);
    if (saved != expected) throw const VisibilityConflict();
    // A space kept from the saved choice is not re-verified; an added one
    // needs a relationship read here or verified now.
    final related = {
      for (final ref in _refs().refs)
        if ((ref.freshness == RefFreshness.local ||
                ref.freshness == RefFreshness.verified) &&
            (ref.status == RefStatus.active || ref.status == RefStatus.paused))
          ref.networkId,
    };
    final kept = saved.audience == VisibilityAudience.chosenSpaces
        ? saved.workspaces
        : const <String>{};
    if (audience.workspaces
        .any((ref) => !kept.contains(ref) && !related.contains(ref))) {
      throw ArgumentError('choose spaces you belong to');
    }
    _me.visibility = _me.visibility.withField(
      field,
      audience.audience == VisibilityAudience.chosenSpaces
          ? audience
          : FieldAudience(audience.audience),
    );
    visibilityWrites++;
    onWrite?.call();
    if (replyLost != null) throw VisibilityReplyLost(replyLost!);
    return _me.visibility
        .withAbout(_me.profession, _me.bio)
        .withHome(homeInstallationId);
  }

  /// The local ids [refs] name on this home; another home's are no space here.
  Set<String> _local(Set<String> refs) => {
        for (final ref in refs)
          if (ref.startsWith('$homeInstallationId:'))
            ref.substring(homeInstallationId.length + 1),
      };

  /// Whether [viewerSpaces] meets [choice].
  bool _meets(FieldAudience choice, Set<String> owner,
      Set<String>? viewerSpaces, {required bool signedIn}) {
    switch (choice.audience) {
      case VisibilityAudience.nobody:
        return false;
      case VisibilityAudience.signedIn:
        return signedIn;
      case VisibilityAudience.mySpaces:
        return viewerSpaces != null && viewerSpaces.intersection(owner).isNotEmpty;
      case VisibilityAudience.chosenSpaces:
        return viewerSpaces != null &&
            viewerSpaces
                .intersection(owner)
                .any(_local(choice.workspaces).contains);
    }
  }

  AccountView _view(FakeAccount account, Set<String>? viewerSpaces,
      {required bool signedIn, bool owner = false}) {
    bool shows(VisibilityField field) => owner || _meets(
        account.visibility.of(field), account.spaces, viewerSpaces,
        signedIn: signedIn);
    String? keep(VisibilityField field, String value) =>
        shows(field) && value.isNotEmpty ? value : null;
    return AccountView(
      presenceShared: shows(VisibilityField.presence),
      name: shows(VisibilityField.identity) ? account.name : null,
      profession: keep(VisibilityField.about, account.profession),
      bio: keep(VisibilityField.about, account.bio),
      whatsapp: keep(VisibilityField.contactChannels, account.whatsapp),
      email: keep(VisibilityField.contactChannels, account.email),
      presence: keep(VisibilityField.presence, account.presence),
      canMessage: shows(VisibilityField.reachability),
    );
  }

  @override
  Future<AccountView> previewMyAccount(PreviewAudience audience) async =>
      switch (audience) {
        // Somebody in one of my spaces: every space I am in is shared.
        PreviewAudience.mySpaces => _view(_me, _me.spaces, signedIn: true),
        // A stranger with an account: no space in common.
        PreviewAudience.signedIn => _view(_me, const {}, signedIn: true),
        // Only me: everything, as I see myself.
        PreviewAudience.nobody => _view(_me, null, signedIn: true, owner: true),
        // #4809 -- the preview reads the published card itself; never asked here.
        PreviewAudience.public => const AccountView(),
      };

  @override
  Future<AccountView> visibleAccount(String userId) async {
    final target = accounts[userId];
    if (target == null) return const AccountView();
    return _view(target, _me.spaces, signedIn: true);
  }

  /// The accounts that published a public profile (0389).
  final Set<String> published = {};

  @override
  Future<bool> myPublicProfile() async => published.contains(_currentUser());

  @override
  Future<void> setPublicProfile({required bool publish}) async {
    if (failure != null) throw failure!;
    publish ? published.add(_currentUser()) : published.remove(_currentUser());
  }

  @override
  Future<PublicPerson?> publicPerson(String userId) async {
    final account = accounts[userId];
    if (account == null || !published.contains(userId)) return null;
    // #4809 -- as the server's card: the profession and the bio only while About is shown to anyone signed in.
    final about =
        account.visibility.of(VisibilityField.about).audience ==
        VisibilityAudience.signedIn;
    return PublicPerson(
      name: account.name,
      profession: about ? account.profession : '',
      bio: about ? account.bio : '',
    );
  }
}

/// #2211 — the linked servers' side of the account layer in memory: each
/// server's spaces and my visibility there, by source.
class FakeLinkedMeRepository implements LinkedMeRepository {
  /// Linked servers' spaces, by source; a source in [unavailable] throws.
  final Map<String, List<LinkedSpace>> linkedSpaces = {};
  final Set<String> unavailable = {};

  /// My visibility on each linked server, by source.
  final Map<String, MyVisibility> linkedVisibility = {};

  @override
  Future<List<LinkedSpace>> spaces(String source) async {
    if (unavailable.contains(source)) throw StateError('server unavailable');
    return linkedSpaces[source] ?? const [];
  }

  @override
  Future<MyVisibility> visibility(String source) async {
    if (unavailable.contains(source)) throw StateError('server unavailable');
    return linkedVisibility[source] ?? MyVisibility.defaults;
  }

  @override
  Future<void> setVisibility(
    String source,
    VisibilityField field,
    FieldAudience audience, {
    FieldAudience? expected,
  }) async {
    if (unavailable.contains(source)) throw StateError('server unavailable');
    final held = (linkedVisibility[source] ?? MyVisibility.defaults).of(field);
    if (expected != null && !_sameAudience(held, expected)) {
      throw const VisibilityConflict();
    }
    // 0392 — the same cap as at home; chosen spaces are not offered there.
    if (!field.allowedAudiences.contains(audience.audience) ||
        audience.audience == VisibilityAudience.chosenSpaces) {
      throw ArgumentError('not an audience for ${field.wire} there');
    }
    linkedVisibility[source] =
        (linkedVisibility[source] ?? MyVisibility.defaults)
            .withField(field, audience);
  }
}

/// #4810 -- the same choice: one audience, and the same spaces when it names some.
bool _sameAudience(FieldAudience a, FieldAudience b) =>
    a.audience == b.audience &&
    a.workspaces.length == b.workspaces.length &&
    a.workspaces.containsAll(b.workspaces);
