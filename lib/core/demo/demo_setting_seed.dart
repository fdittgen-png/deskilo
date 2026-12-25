// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3549 -- the setting values the Demo's spaces start with. The practice
// (#3863: Berlin, without places) is a practice beside the coworking spaces,
// so the business kinds show in the Demo; every other space, Leipzig
// included, keeps the registry default (coworking).
import '../../features/workspace/domain/business_profile.dart';
import '../../features/workspace/domain/known_business_kind.dart';
import '../settings/settings.dart';
import 'demo_space_ids.dart';

/// The main kind the space [workspaceId] says it is in the seed; null for one that says none.
KnownBusinessKind? demoSeedKind(String workspaceId) {
  for (final v in demoSettingSeed) {
    if (v.workspaceId == workspaceId && v.key == businessKindKey) return KnownBusinessKind.fromCode('${v.value}');
  }
  return null;
}

const List<SettingVersion> demoSettingSeed = [
  SettingVersion(
    scope: SettingScope.workspace,
    workspaceId: demoPracticeSpaceId,
    key: businessKindKey,
    value: 'practice',
    validFrom: 'v1',
  ),
  // #4168 — Kessler Conseil is explicitly a freelancer: Me names it.
  SettingVersion(
    scope: SettingScope.workspace,
    workspaceId: demoFreelancerSpaceId,
    key: businessKindKey,
    value: 'freelancer',
    validFrom: 'v1',
  ),
  // #4365 — the Épicerie du Marché is a shop, a grocery.
  SettingVersion(
    scope: SettingScope.workspace,
    workspaceId: demoShopSpaceId,
    key: businessKindKey,
    value: 'shop',
    validFrom: 'v1',
  ),
  SettingVersion(
    scope: SettingScope.workspace,
    workspaceId: demoShopSpaceId,
    key: businessShopTypeKey,
    value: 'grocery',
    validFrom: 'v1',
  ),
  // #3631 — Studio Brighton is a studio.
  SettingVersion(
    scope: SettingScope.workspace,
    workspaceId: demoStudioSpaceId,
    key: businessKindKey,
    value: 'studio',
    validFrom: 'v1',
  ),
  // The reference business, whose massage asks a deposit, keeps a deposit forfeited on a late cancellation or a
  // missed appointment as invoiced: the owner's choice, so the Demo shows a kept deposit.
  SettingVersion(
    scope: SettingScope.workspace,
    workspaceId: demoFirstSpaceId,
    key: 'sessions.kept_deposit_treatment',
    value: 'kept_invoiced',
    validFrom: 'v1',
  ),
];
