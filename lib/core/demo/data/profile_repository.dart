// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

import 'package:deskilo/core/data/media_reference_steps.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/phone/phone_entry.dart';
import 'package:deskilo/core/privacy/privacy_policy.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/profile/domain/privacy_notice.dart';
import 'package:deskilo/features/profile/domain/profile.dart';
import 'package:deskilo/features/profile/domain/profile_repository.dart';
import 'package:deskilo/features/profile/domain/rights_request.dart';

import 'demo_answered_requests.dart';
import 'fixture_clock.dart';

/// In-memory [ProfileRepository] for widget/unit tests (#223).
class FakeProfileRepository implements ProfileRepository {
  /// #886 — the last identity written, for assertions.
  PersonalInfo? lastPersonalInfo;

  @override
  Future<void> updatePersonalInfo(PersonalInfo info) async {
    final mine = _mine;
    if (mine == null) throw StateError('not signed in');
    final n = info.normalized();
    lastPersonalInfo = n;
    _replaceMine(mine.copyWith(
        identity: n, countryCode: n.countryCode, vatId: n.vatId));
  }

  @override
  Future<void> updateInvoiceIdentity({
    required String address,
    required String countryCode,
    required String vatId,
  }) async {
    if (failing) throw StateError('invoice identity write failed');
    final mine = _mine;
    // One copyWith, like the server's one row update (#1532).
    if (mine != null) {
      _replaceMine(mine.copyWith(
        address: address.trim(),
        countryCode: countryCode.trim().toUpperCase(),
        vatId: vatId.trim(),
      ));
    }
  }

  /// #751 — every seeded profile counts as having accepted the current
  /// policy unless [accepted] is false: the consent gate belongs to
  /// consent_test, not to every other widget test.
  FakeProfileRepository({
    List<Profile>? profiles,
    this.myUserId = 'user-1',
    bool accepted = true,
  }) : profiles = (profiles ??
            [
              // #751 — accepted, so the consent gate stays out of every
              // other test's way; consent_test seeds an unaccepted one.
              Profile(
                id: 'user-1',
                displayName: 'Test User',
                privacyAcceptedVersion: kPrivacyPolicyVersion,
                privacyAcceptedAt: DateTime.utc(2026, 8, 30),
              ),
            ])
            .map((p) => accepted && p.privacyAcceptedVersion == null
                ? p.copyWith(
                    privacyAcceptedVersion: kPrivacyPolicyVersion,
                    privacyAcceptedAt: DateTime.utc(2026, 8, 30),
                  )
                : p)
            .toList();

  final List<Profile> profiles;
  /// Who is signed in. Mutable so a Demo persona switch can move it
  /// (#1514/#1376): the profile rows stay, the "mine" pointer moves,
  /// exactly as signing in as somebody else does.
  String myUserId;

  /// When true, every write throws — for failure-path tests.
  bool failing = false;

  /// Number of [touchLastSeen] calls (heartbeat assertions).
  int touchCount = 0;

  /// #751 — versions accepted through [acceptPrivacyPolicy].
  final acceptedPolicyVersions = <String>[];

  /// #1914 — what the server would publish; the installation notice is
  /// the shipped version unless a test says otherwise.
  PrivacyNotices notices = const PrivacyNotices(
    installation: PrivacyNotice(
      version: kPrivacyPolicyVersion,
      controllerName: 'Demo space operator',
      controllerContact: 'privacy@demo.invalid',
      rightsContact: 'privacy@demo.invalid',
      retention: 'as the privacy policy describes',
      recipients: [],
    ),
  );

  /// #1914 — `<workspace>:<version>` acknowledged through the fake.
  final acknowledgedNotices = <String>[];

  @override
  Future<PrivacyNotices> fetchPrivacyNotices(String? workspaceId) async =>
      PrivacyNotices(
        installation: notices.installation,
        workspace: notices.workspace,
        workspaceId: workspaceId,
        acknowledgedVersions: {
          ...notices.acknowledgedVersions,
          ...acknowledgedNotices,
        },
      );

  /// #1915 — requests filed through the fake, newest first.
  final rightsRequests = <RightsRequest>[];

  /// What else of the person needs their profile when they erase in the business of an id; null where a test says it itself.
  /// It names the other businesses the person is a member of.
  List<String> Function(String workspaceId)? neededElsewhere;

  /// The businesses the person has left and not had erased.
  final List<LeftBusiness> leftBusinesses = [];

  /// Notes that the person has left the business [id], named [name].
  void left(String id, String name) => leftBusinesses.add(LeftBusiness(id: id, name: name));

  @override
  Future<List<LeftBusiness>> fetchMyLeftBusinesses() async => List.of(leftBusinesses);

  /// #1915 — what [previewMyErasure] answers.
  ErasurePreview erasurePreview = const ErasurePreview();

  @override
  Future<RightsRequest> submitRightsRequest({
    required String workspaceId,
    required String kind,
    required String details,
    required String clientRequestId,
  }) async {
    final existing =
        rightsRequests.where((r) => r.id == clientRequestId).firstOrNull;
    if (existing != null) return existing;
    final now = kTestNow;
    final request = RightsRequest(
      id: clientRequestId,
      workspaceId: workspaceId,
      kind: kind,
      details: details,
      status: 'received',
      receivedAt: now,
      dueOn: DateTime(now.year, now.month + 1, now.day),
    );
    rightsRequests.insert(0, request);
    return request;
  }

  /// #3278 — what the privacy admin's actions did, for assertions.
  final privacyIncidents = <({String kind, String note})>[];

  /// #3278 — how many holders of `managePrivacy` an incident tells in the fake.
  int privacyHolders = 1;

  @override
  Future<void> updateBirthday(DateTime? birthday) async {
    if (failing) throw StateError('birthday write failed');
    final mine = _mine;
    if (mine == null) throw StateError('not signed in');
    if (birthday != null && !birthdayPlausible(birthday, kTestNow)) {
      throw StateError('a birthday is not before 1900 or in the future');
    }
    _replaceMine(mine.withBirthday(birthday));
  }

  @override
  Future<List<RightsRequest>> fetchWorkspaceRightsRequests(
    String workspaceId,
  ) async => [
    for (final r in rightsRequests)
      if (r.workspaceId == workspaceId) r,
  ];

  void _replaceRequest(String id, RightsRequest Function(RightsRequest) f) {
    final i = rightsRequests.indexWhere((r) => r.id == id);
    if (i < 0) throw StateError('no such rights request');
    rightsRequests[i] = f(rightsRequests[i]);
  }

  RightsRequest _request(String id) =>
      rightsRequests.firstWhere((r) => r.id == id);

  @override
  Future<RightsRequest> recordRightsRequest({
    required String workspaceId,
    required String memberId,
    required String kind,
    required String details,
    required DateTime receivedAt,
  }) async {
    if (failing) throw StateError('only the space\'s controller records a rights request');
    if (!rightsRequestKinds.contains(kind)) throw StateError('unknown kind');
    final request = RightsRequest(
      id: 'rr-${rightsRequests.length + 1}',
      workspaceId: workspaceId,
      memberId: memberId,
      kind: kind,
      details: details.trim(),
      status: 'received',
      receivedAt: receivedAt,
      dueOn: DateTime(receivedAt.year, receivedAt.month + 1, receivedAt.day),
    );
    rightsRequests.insert(0, request);
    return request;
  }

  @override
  Future<RightsRequest> extendRightsRequest({
    required String requestId,
    required String reason,
  }) async {
    if (failing) throw StateError('only the space\'s controller decides a rights request');
    final before = _request(requestId);
    if (before.status != 'received') {
      throw StateError('a rights request is extended once, while it is open');
    }
    if (reason.trim().length < 10) {
      throw StateError('an extension states its reason');
    }
    _replaceRequest(
      requestId,
      (r) => RightsRequest(
        id: r.id,
        workspaceId: r.workspaceId,
        memberId: r.memberId,
        kind: r.kind,
        status: 'extended',
        receivedAt: r.receivedAt,
        dueOn: r.dueOn,
        details: r.details,
        extendedDueOn: DateTime(r.dueOn.year, r.dueOn.month + 2, r.dueOn.day),
        extensionReason: reason.trim(),
      ),
    );
    return _request(requestId);
  }

  @override
  Future<RightsRequest> completeRightsRequest({
    required String requestId,
    Map<String, Object?> outcome = const {},
    String? refusalReason,
  }) async {
    if (failing) throw StateError('only the space\'s controller decides a rights request');
    final before = _request(requestId);
    if (before.status == 'completed' || before.status == 'refused') {
      throw StateError('a closed rights request stays closed');
    }
    if (refusalReason != null) {
      if (refusalReason.trim().length < 10) {
        throw StateError('a refusal states its reason');
      }
    } else if (outcome.isEmpty) {
      throw StateError('an outcome names each store as removed, corrected, restricted, retained (with basis and period), pending_external or failed');
    }
    _replaceRequest(
      requestId,
      (r) => RightsRequest(
        id: r.id,
        workspaceId: r.workspaceId,
        memberId: r.memberId,
        kind: r.kind,
        status: refusalReason == null ? 'completed' : 'refused',
        receivedAt: r.receivedAt,
        dueOn: r.dueOn,
        details: r.details,
        extendedDueOn: r.extendedDueOn,
        extensionReason: r.extensionReason,
        refusalReason: refusalReason?.trim(),
        outcome: outcome,
      ),
    );
    return _request(requestId);
  }

  @override
  Future<int> recordPrivacyIncident({
    required String workspaceId,
    required String kind,
    required String note,
    required String requestId,
  }) async {
    if (failing) throw StateError('not allowed to record a privacy incident');
    final content = (workspaceId, kind, note);
    if (_incidents.answerTo(requestId, content) case final told?) return told;
    if (!privacyIncidentKinds.contains(kind)) throw StateError('unknown incident kind');
    if (note.length > 1000) {
      throw StateError('the note is limited to 1000 characters');
    }
    privacyIncidents.add((kind: kind, note: note.trim()));
    return _incidents.keep(requestId, content, privacyHolders);
  }

  /// How many people each incident told, by the request of each.
  final _incidents = DemoAnsweredRequests<int>();

  @override
  Future<List<RightsRequest>> fetchMyRightsRequests() async =>
      List.of(rightsRequests);

  @override
  Future<ErasurePreview> previewMyErasure(String workspaceId) async {
    final others = neededElsewhere?.call(workspaceId);
    if (others == null) return erasurePreview;
    final needs = [for (final name in others) ProfileNeed(ProfileNeedKind.member, business: name)];
    final profile = [ErasureStore(store: ErasureStoreKind.profile.wire, count: 1, keptFor: needs)];
    return erasurePreview.and(needs.isEmpty ? ErasurePreview(removed: profile) : ErasurePreview(retained: profile));
  }

  @override
  Future<void> acknowledgeWorkspaceNotice(
    String workspaceId,
    String version,
  ) async {
    if (notices.workspace?.version != version) {
      throw StateError('that is not the current privacy notice of this space');
    }
    acknowledgedNotices.add('$workspaceId:$version');
  }

  @override
  Future<void> acceptPrivacyPolicy(String version) async {
    if (failing) throw StateError('failing');
    acceptedPolicyVersions.add(version);
    final mine = _mine;
    _replaceMine((mine ?? Profile(id: myUserId)).copyWith(
      privacyAcceptedVersion: version,
      privacyAcceptedAt: DateTime.utc(2026, 8, 30, 10),
    ));
  }

  Profile? get _mine {
    final index = profiles.indexWhere((p) => p.id == myUserId);
    return index == -1 ? null : profiles[index];
  }

  void _replaceMine(Profile updated) {
    final index = profiles.indexWhere((p) => p.id == myUserId);
    if (index == -1) {
      profiles.add(updated);
    } else {
      profiles[index] = updated;
    }
  }

  /// #1650 — when true, [fetchMyProfile] throws: the row could not be
  /// read, which is not the same as no row.
  bool fetchFailing = false;

  @override
  Future<Profile?> fetchMyProfile() async {
    if (fetchFailing) throw StateError('fetchMyProfile failing (test)');
    return _mine;
  }

  /// Every id list a caller asked for (#962 pins that no empty id is
  /// ever requested).
  final List<List<String>> requestedIds = [];

  /// The workspace each [requestedIds] entry was asked for (#1833).
  final List<String> requestedWorkspaces = [];

  @override
  Future<List<Profile>> fetchProfiles(
    String workspaceId,
    List<String> userIds,
  ) async {
    requestedIds.add(List.of(userIds));
    requestedWorkspaces.add(workspaceId);
    return profiles.where((p) => userIds.contains(p.id)).toList();
  }

  @override
  Future<void> updateWhatsapp(PhoneEntry number) async {
    if (failing) throw StateError('updateWhatsapp failing (test)');
    if (!number.isEmpty && !number.isValidated) {
      throw StateError('a WhatsApp number is saved validated or not at all');
    }
    final mine = _mine ?? Profile(id: myUserId);
    _replaceMine(mine.withWhatsapp(
      whatsapp: number.e164 ?? '',
      typed: number.isEmpty ? '' : number.typed.trim(),
    ));
  }


  @override
  Future<void> updateStatusText(String statusText) async {
    if (failing) throw StateError('updateStatusText failing (test)');
    final mine = _mine ?? Profile(id: myUserId);
    _replaceMine(mine.copyWith(statusText: statusText));
  }

  /// #496 — the last preferred-locale write.
  String preferredLocale = '';

  @override
  Future<void> setPreferredLocale(String locale) async {
    preferredLocale = locale;
  }

  /// #711 — the last saved format preferences, for assertions.
  FormatPrefs formatPrefs = FormatPrefs.defaults;

  @override
  Future<void> setFormatPrefs(FormatPrefs prefs) async {
    formatPrefs = prefs;
    final updated = [for (final p in profiles) p.copyWith(formatPrefs: prefs)];
    profiles
      ..clear()
      ..addAll(updated);
  }

  @override
  Future<void> touchLastSeen() async {
    if (failing) throw StateError('touchLastSeen failing (test)');
    touchCount += 1;
    final mine = _mine ?? Profile(id: myUserId);
    _replaceMine(mine.copyWith(lastSeenAt: kTestNow.toUtc()));
  }

  /// Photo path → stored bytes, seeded by tests or written by [setAvatar].
  final avatarBytes = <String, Uint8List>{};

  /// The profile column refuses its write while true, after the upload of
  /// a new photo or before the removal of the old one (the half-way case).
  bool avatarColumnFails = false;

  var _avatarUploads = 0;

  /// The same order as the server's: a new path per photo, the column moved
  /// to it, then the old photo removed; a removal clears the column first.
  MediaReferenceSteps _avatarSteps([Uint8List? bytes]) => MediaReferenceSteps(
        area: 'profile',
        upload: (path) async => avatarBytes[path] = bytes!,
        publish: (path) async {
          if (avatarColumnFails) {
            throw StateError('profile column write failing (test)');
          }
          _setMyAvatarPath(path);
        },
        remove: (path) async => avatarBytes.remove(path),
      );

  String? get _myAvatarPath => _mine?.avatarPath;

  void _setMyAvatarPath(String? path) {
    if (path != null) {
      _replaceMine((_mine ?? Profile(id: myUserId)).copyWith(avatarPath: path));
      return;
    }
    final index = profiles.indexWhere((p) => p.id == myUserId);
    if (index != -1) {
      final mine = profiles[index];
      profiles[index] = Profile(
        id: mine.id,
        displayName: mine.displayName,
        whatsapp: mine.whatsapp,
        statusText: mine.statusText,
        lastSeenAt: mine.lastSeenAt,
        // avatarPath deliberately dropped — copyWith can't null it.
      );
    }
  }

  @override
  Future<void> setAvatar({
    required Uint8List bytes,
    required String contentType,
  }) async {
    if (failing) throw StateError('setAvatar failing (test)');
    _avatarUploads += 1;
    await _avatarSteps(bytes).replace(
      candidate: '$myUserId/avatar-$_avatarUploads',
      previous: _myAvatarPath,
    );
  }

  @override
  Future<void> clearAvatar() async {
    if (failing) throw StateError('clearAvatar failing (test)');
    await _avatarSteps().clear(previous: _myAvatarPath);
  }

  @override
  Future<Uint8List?> fetchAvatarBytes(String avatarPath) async =>
      avatarBytes[avatarPath];
}
