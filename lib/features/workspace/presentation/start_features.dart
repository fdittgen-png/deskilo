// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the selected business started with, for the "Changed" of the Features
// screen. Read in the presentation: the country's VAT rates are only told to a
// widget.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/settled_value.dart';
import '../domain/business_start_draft.dart';
import '../domain/business_start_plan.dart';
import '../domain/feature_switch_rows.dart';
import '../domain/known_business_kind.dart';
import '../domain/workspace.dart';
import '../domain/workspace_feature.dart';
import '../providers/business_kind_providers.dart';
import '../providers/usual_vat_rates.dart';

/// The functions [workspace] had on its first day: those a new business of its kinds is created with, or the general
/// ones while its kind is not said, not known to this app or not read yet.
Set<WorkspaceFeature> watchStartFeatures(WidgetRef ref, Workspace? workspace) {
  final said = ref.watch(saidBusinessKindsProvider).settled;
  final profile = ref.watch(businessProfileProvider).settled;
  final kinds = ref.watch(businessKindsProvider).settled;
  final main = KnownBusinessKind.fromCode(profile?.kind);
  if (workspace == null || said == null || profile == null || main == null) return generalStartFeatures;
  if (kinds == null || !kinds.any((k) => k.code == main.code)) return generalStartFeatures;
  final rates = ref.watch(usualVatRatesProvider)(ref, workspace.countryCode);
  return startFeaturesOf(
    BusinessStartDraft(kind: main, moreKinds: {...said}..remove(main), shopType: profile.shopType),
    place: (country: workspace.countryCode, hasVat: rates.isNotEmpty),
    kinds: kinds,
    withTwin: workspace.pairId.isNotEmpty,
  );
}
