// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3732 (1051) -- the words of the app availability codes, registered with
// the core table (lib/core/trace/feature_refusals.dart) at start. The receipt
// form also says a DKY03 under the field its detail names.
import '../../../core/codes/dk_code.dart';
import '../../../core/trace/feature_refusals.dart';
import '../../../l10n/app_localizations.dart';

/// Registers the app availability words.
void registerAppAvailabilityRefusals() =>
    FeatureRefusals.register(_appAvailabilityWords);

String? _appAvailabilityWords(
  AppLocalizations l10n,
  String code,
  String? details,
) => switch (code) {
  // DKY01: a floor-raising migration ran before the earliest day (app_floor_raise_check).
  DkCode.dky01 => l10n.refusalAppFloorNotYet,
  // DKY02: a receipt is append-only.
  DkCode.dky02 => l10n.refusalAppReceiptKept,
  // DKY03: a receipt the server refuses; the detail names the field.
  DkCode.dky03 => l10n.refusalAppReceiptInvalid,
  _ => null,
};
