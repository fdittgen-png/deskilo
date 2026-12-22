// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a production authorisation the server refuses, registered with
// the core table (lib/core/trace/feature_refusals.dart) at start.
import '../../../core/codes/dk_code.dart';
import '../../../core/trace/feature_refusals.dart';

/// Registers the national channel's words.
void registerNationalChannelRefusals() =>
    FeatureRefusals.register((l10n, code, details) => code == DkCode.dki10 ? l10n.nationalChannelsRefused : null);
