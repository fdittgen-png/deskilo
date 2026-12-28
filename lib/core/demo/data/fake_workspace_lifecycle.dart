// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2597 -- the in-memory half of WorkspaceLifecycle: moved verbatim out of the part
// files; the state it reads is `FakeWorkspaceState`.
import 'dart:async';

import 'package:deskilo/features/workspace/domain/creation_room.dart';
import 'package:deskilo/features/workspace/domain/feature_flags_write.dart';
import 'package:deskilo/features/workspace/domain/membership_repository.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_identity_repository.dart';
import 'package:deskilo/features/workspace/domain/workspace_lifecycle_repository.dart';
import 'package:deskilo/features/workspace/domain/workspace_overview.dart';
import 'package:deskilo/features/workspace/domain/workspace_settings_save.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show vatRegimeWire;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../../country/till_countries.g.dart';
import '../../trace/trace_logger.dart';
import 'demo_feature_gate.dart';
import 'demo_workspace_domain.dart';
import 'fake_workspace_state.dart';

/// The functions a country without a till leaves off.
const _tillFeatures = {'counterReceipts', 'counterTillSessions'};

/// The functions of [start] a business in [country] gets; as on the server, a till stays off where there is none.
Map<String, bool> _startFlags(BusinessStart? start, String country) => {
  for (final MapEntry(:key, :value) in (start?.flags ?? const <String, bool>{}).entries)
    if (!value || !_tillFeatures.contains(key) || countriesWithTill.contains(country.toUpperCase())) key: value,
};

/// The write of a business's switches in the Demo, refused when `expected` is no longer what is stored.
typedef DemoSwitchWrite =
    Future<void> Function(String workspaceId, Map<String, bool> flags, {Map<String, bool>? expected});

/// Runs [write]; false when the switches moved meanwhile, and then nothing was written.
Future<bool> demoSwitchesWritten(Future<void> Function() write) async {
  try {
    await write();
    return true;
  } on FeatureFlagsConflict catch (e, st) {
    TraceLogger.instance.log(TraceLevel.debug, 'demo', 'the switches moved meanwhile', error: e, stackTrace: st);
    return false;
  }
}

mixin FakeWorkspaceLifecycle on FakeWorkspaceState
    implements
        WorkspaceLifecycleRepository,
        WorkspaceIdentityRepository,
        MembershipRepository {
  /// What each business was created with, by its id.
  final businessStarts = <String, BusinessStart>{};

  /// Whether the kinds changed since they were read: a creation with a start is refused then, once.
  bool kindProfileMoved = false;

  /// Keeps the kind and the answers of a new business where the Demo reads them; null: only [businessStarts] has them.
  Future<void> Function(String workspaceId, BusinessStart start, String requestId)? keepBusinessStart;

  /// Workspace-wide dev mode (#419): mirrors the 0081 column + RPC.
  /// Admin-gated like the server; [applyDevMode] seeds the initial state.
  void applyDevMode({required bool enabled}) {
    for (var i = 0; i < workspaces.length; i++) {
      workspaces[i] = workspaces[i].copyWith(devMode: enabled);
    }
  }

  @override
  Future<void> setDevMode(String workspaceId, {required bool enabled}) async {
    if (!myMember.canAdminister) {
      throw const PostgrestException(
          message: 'not an admin of this workspace', code: DkCode.dkn01);
    }
    final i = workspaces.indexWhere((w) => w.id == workspaceId);
    if (i >= 0) workspaces[i] = workspaces[i].copyWith(devMode: enabled);
  }

  @override
  Future<List<Workspace>> fetchMyWorkspaces() async {
    if (fetchFailure case final failure?) throw failure;
    return List.of(workspaces);
  }

  @override
  Future<bool> isPlatformOwner() async => platformOwner;
  @override
  Future<List<WorkspaceOverview>> fetchAllWorkspaces() async {
    if (!platformOwner) {
      throw const PostgrestException(
          message: 'platform owners only', code: DkCode.dkn01);
    }
    return List.of(allWorkspaces);
  }

  @override
  Future<List<WorkspaceOwner>> fetchWorkspaceOwners(String workspaceId) async {
    if (!platformOwner) {
      throw const PostgrestException(
          message: 'platform owners only', code: DkCode.dkn01);
    }
    ownerReads.add(workspaceId);
    return List.of(ownersByWorkspace[workspaceId] ?? const []);
  }

  /// Whether this server takes a new business, and how often it was asked.
  CreationRoom room = CreationRoom.open;
  int roomReads = 0;

  @override
  Future<CreationRoom> creationRoom() async {
    roomReads++;
    return room;
  }

  @override
  Future<String> createWorkspace(NewWorkspace creation) async {
    final NewWorkspace(:name, :countryCode, :currencyCode, :timezone, :environment) = creation;
    final NewWorkspace(:withTwin, :requestId, :templateId, :start) = creation;
    // #1303 — the server's replay rule: one workspace per request id.
    final replayed = requestId == null ? null : createdByRequest[requestId];
    if (replayed != null) return replayed;
    if (start != null && requestId == null) throw ArgumentError.notNull('requestId');
    if (start != null && kindProfileMoved) {
      kindProfileMoved = false;
      throw const BusinessStartProfileChanged();
    }
    createRequests.add((
      requestId: requestId,
      templateId: templateId,
      withTwin: withTwin,
    ));
    final failure = createFailure;
    if (failure != null) {
      createFailure = null;
      throw failure;
    }
    final workspace = Workspace(
      id: 'ws-created-${nextId++}',
      rolePermissions: everydayMatrix(),
      name: name,
      countryCode: countryCode,
      currencyCode: currencyCode,
      timezone: timezone,
      inviteCode: 'NEWCODE$nextId',
      // #917 — what the server's default does, mirrored here.
      environment: environment.wire,
      vatRegime: start?.tax == null ? 'not_subject' : vatRegimeWire(start!.tax!.regime),
      vatRegimeConfirmedAt: start?.tax == null ? null : DateTime.utc(2026), // confirmed with it
      featureFlags: _startFlags(start, countryCode),
    );
    workspaces.add(workspace);
    if (requestId != null) createdByRequest[requestId] = workspace.id;
    if (start != null) {
      businessStarts[workspace.id] = start;
      await keepBusinessStart?.call(workspace.id, start, requestId!);
    }
    return workspace.id;
  }

  @override
  Future<String> createWorkspaceTwin(String workspaceId) async {
    final index = workspaces.indexWhere((w) => w.id == workspaceId);
    if (index < 0) throw StateError('unknown workspace');
    demoRequireFeature(this, WorkspaceFeature.environmentPairs, workspaceId: workspaceId, ownerOnly: true);
    final source = workspaces[index];
    if (source.pairId.isNotEmpty) {
      throw StateError('this workspace already has its twin');
    }
    final pair = 'pair-${twinsCreated.length + 1}';
    workspaces[index] = source.copyWith(pairId: pair);
    final twin = source.copyWith(
      id: '${source.id}-twin',
      pairId: pair,
      environment: source.environment == 'prod' ? 'dev' : 'prod',
    );
    workspaces.add(twin);
    twinsCreated.add(twin.id);
    return twin.id;
  }

  @override
  Future<void> setWorkspaceEnvironment(
    String workspaceId,
    WorkspaceEnvironment environment,
  ) async {
    lastEnvironment = environment.wire;
    final index = workspaces.indexWhere((w) => w.id == workspaceId);
    if (index >= 0) {
      if (!workspaces[index].isDevelopment) onceLive.add(workspaceId);
      workspaces[index] = workspaces[index].copyWith(
        environment: environment.wire,
      );
    }
  }

  @override
  Future<String> setWorkspaceCode(String workspaceId, String code) async {
    final normalized = code.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{4,20}$').hasMatch(normalized)) {
      throw StateError('workspace ID must be 4-20 letters or digits');
    }
    final i = workspaces.indexWhere((w) => w.id == workspaceId);
    if (i >= 0) workspaces[i] = workspaces[i].copyWith(inviteCode: normalized);
    return normalized;
  }

  @override
  Future<void> setFeatureFlags(
    String workspaceId,
    Map<String, bool> flags, {
    Map<String, bool>? expected,
  }) async {
    final i = workspaces.indexWhere((w) => w.id == workspaceId);
    if (i < 0) throw StateError('unknown workspace $workspaceId');
    flagExpectations.add(expected == null ? null : Map.of(expected));
    if (flagWriteErrorNext case final error?) {
      flagWriteErrorNext = null;
      throw error;
    }
    if (flagConflictNext) {
      flagConflictNext = false;
      throw FeatureFlagsConflict(expected?.keys.take(1).toList() ?? const []);
    }
    // #1329 — the server compares the read-set through the registry
    // defaults (feature_raw); the fake resolves the same way.
    if (expected != null) {
      final current = resolveEnabledFeatures(workspaces[i].featureFlags);
      final stale = [
        for (final e in expected.entries)
          if (current.any((WorkspaceFeature f) => f.dbKey == e.key) != e.value)
            e.key,
      ]..sort();
      if (stale.isNotEmpty) throw FeatureFlagsConflict(stale);
    }
    flagWrites.add(Map.of(flags));
    // A MERGE, like set_feature_flags (0176, #963).
    workspaces[i] = workspaces[i].copyWith(
      featureFlags: _withMarks(workspaces[i].featureFlags, flags),
    );
    await onFlags?.call(workspaceId);
  }

  /// [stored] with [written] over it, and the marks as the server keeps them: a mark stays while its function is on and a
  /// need of it is off, nobody writes one, and the answer takes it away.
  static Map<String, Object?> _withMarks(Map<String, Object?> stored, Map<String, bool> written) {
    final next = {...stored, ...written}..removeWhere((key, _) => key.endsWith(featureWithoutNeedsSuffix));
    final on = resolveEnabledFeatures(next);
    final works = effectiveFeatures(on);
    return {
      ...next,
      for (final f in featuresWithoutNeeds(stored))
        if (on.contains(f) && !featureManifest[f]!.alsoNeeds.every(works.contains))
          '${f.dbKey}$featureWithoutNeedsSuffix': true,
    };
  }

  @override
  Future<String?> fetchDefaultWorkspaceId() async => serverDefaultWorkspaceId;
  @override
  Future<void> setDefaultWorkspaceId(String? workspaceId) async {
    serverDefaultWorkspaceId = workspaceId;
  }

  @override
  Future<void> resetWorkspace(String workspaceId) async {
    resetWorkspaceCalls.add(workspaceId);
    // #2571 — as on a server: books still under retention refuse the reset.
    final kept = booksKept?.call(workspaceId);
    if (kept != null) {
      throw PostgrestException(
        message:
            'retention: the books of this space are kept; nothing was deleted',
        code: DkCode.dke01,
        details: kept,
      );
    }
  }

  @override
  Future<Workspace> saveWorkspaceSettings(
    String workspaceId,
    WorkspaceSettingsSave save,
  ) async {
    settingsSaves.add(save);
    if (settingsConflictNext) {
      settingsConflictNext = false;
      throw const WorkspaceSettingsConflict();
    }
    if (settingsFailure case final failure?) throw failure;
    // One transaction on the server; here the setters the older tests pin.
    await updateWorkspaceLocale(
      workspaceId,
      countryCode: save.countryCode,
      currencyCode: save.currencyCode,
      timezone: save.timezone,
    );
    await setWorkspaceAddress(workspaceId, save.address.trim());
    await setInvitationTemplates(workspaceId, save.invitationTemplates);
    await setInvitationTemplate(workspaceId, '');
    await setWorkspaceLanguage(workspaceId, save.defaultLocale);
    await setDeskOpacity(workspaceId, save.deskOpacity);
    // #3852 — the paper of the documents; '' follows the country.
    if (save.paper case final paper?) {
      final i = workspaces.indexWhere((w) => w.id == workspaceId);
      if (i >= 0) {
        workspaces[i] = workspaces[i].copyWith(paper: paper.isEmpty ? null : paper);
      }
    }
    if (save.newMemberDefaults case final d?) {
      await setNewMemberDefaults(
        workspaceId,
        d,
      ); // #1563 — absent means "never loaded": the server leaves the key alone
    }
    return workspaces.firstWhere((w) => w.id == workspaceId);
  }
}
