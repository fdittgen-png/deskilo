// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3550 — the Demo's kinds of business, with the profiles the server's newest migration gives them
// (business_kind_profiles.g.dart). The kind is kept in the Demo's settings, as the server keeps it in the registry.
import '../../../features/workspace/domain/business_kind.dart';
import '../../../features/workspace/domain/business_profile.dart';
import '../../settings/settings.dart';
import 'business_kind_profiles.g.dart';
import 'fake_workspace_lifecycle.dart';

/// Where each kind stands in the list an owner chooses from.
const _sortOrders = {
  'coworking': 10,
  'studio': 20,
  'practice': 30,
  'salon': 40,
  'freelancer': 45,
  'shop': 47,
  'service': 50,
  'association': 60,
};

/// The Demo's kinds, as [DemoBusinessKindRepository.kinds] answers them.
final List<BusinessKind> _kinds = [
  for (final MapEntry(key: code, value: sortOrder) in _sortOrders.entries)
    BusinessKind(code: code, sortOrder: sortOrder, profile: demoKindProfile(code)),
];

/// The profile the Demo's kind [code] proposes, the server's own: a Demo business set up as that kind is made with it.
Map<String, bool> demoKindProfile(String code) => businessKindProfiles[code]!;

/// The kinds of business in the Demo: read from the generated profiles, chosen into the Demo's settings.
class DemoBusinessKindRepository implements BusinessKindRepository {
  DemoBusinessKindRepository(this._settings, this._setSwitches);

  final SettingsStore _settings;

  /// Writes the switches of a business where the Demo keeps them.
  final DemoSwitchWrite _setSwitches;

  /// What each request was answered: the same request again gets it and writes nothing.
  final Map<String, BusinessKindApplied> _answered = {};

  @override
  Future<List<BusinessKind>> kinds() async => _kinds;

  @override
  Future<void> setKind(
    String workspaceId, {
    required String kind,
    required List<String> moreKinds,
  }) async {
    await _settings.setValue(
      workspaceId: workspaceId,
      key: businessKindKey,
      value: kind,
    );
    await _settings.setValue(
      workspaceId: workspaceId,
      key: businessMoreKindsKey,
      value: [
        for (final k in moreKinds)
          if (k != kind) k,
      ].join(','),
    );
  }

  @override
  Future<BusinessKindApplied> applyKind(
    String workspaceId, {
    required String requestId,
    required ReviewedKind reviewed,
    required Map<String, bool> flags,
    required Map<String, bool> expected,
    String? shopType,
  }) async => _answered[requestId] ??= await _apply(workspaceId, reviewed, flags, expected, shopType);

  /// Writes one confirmation as the server does: the switches first, which refuse the whole when they moved meanwhile,
  /// then the kinds and the type of shop.
  Future<BusinessKindApplied> _apply(
    String workspaceId,
    ReviewedKind reviewed,
    Map<String, bool> flags,
    Map<String, bool> expected,
    String? shopType,
  ) async {
    if (flags.isNotEmpty && !await demoSwitchesWritten(() => _setSwitches(workspaceId, flags, expected: expected))) {
      return BusinessKindApplied(
        kindStage: ApplyStage.refused.wire,
        flagsStage: ApplyStage.refused.wire,
        refusal: 'flags_moved',
      );
    }
    await setKind(workspaceId, kind: reviewed.kind, moreKinds: reviewed.moreKinds);
    if (shopType != null) {
      await _settings.setValue(workspaceId: workspaceId, key: businessShopTypeKey, value: shopType);
    }
    return BusinessKindApplied(
      kindStage: ApplyStage.applied.wire,
      flagsStage: flags.isEmpty ? ApplyStage.none.wire : ApplyStage.applied.wire,
    );
  }
}
