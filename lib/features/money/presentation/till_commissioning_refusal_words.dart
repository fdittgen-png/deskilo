// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4932 -- the till commissioning's refusals with their words, registered with the core table
// (lib/core/trace/feature_refusals.dart) at start:
//   DKL01 `not_commissioned`   the till's evidence is missing or stale, and no exemption runs;
//   DKL01 `tse_outage_cutoff`  the German TSE has been out past the cutoff, and the owner has not reopened selling.
// Any other reason of DKL01 keeps the counter's own words.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/codes/dk_code.dart';
import '../../../core/trace/feature_refusals.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/till_commissioning.dart';

/// Registers the till commissioning's words.
void registerTillCommissioningRefusals() =>
    FeatureRefusals.register(_tillCommissioningWords);

String? _tillCommissioningWords(
  AppLocalizations l10n,
  String code,
  String? details,
) {
  if (code != DkCode.dkl01 || details == null || details.isEmpty) return null;
  final String? reason;
  try {
    reason = JsonReader.of(
      jsonDecode(details),
      context: 'till_commissioning_refusal',
    ).stringOrNull('reason');
  } on Object catch (e, st) {
    // a detail that is not our JSON is no hint: the counter's words stand
    TraceLogger.instance.warn(
      'money',
      'a till commissioning refusal detail is not readable',
      error: e,
      stackTrace: st,
    );
    return null;
  }
  return switch (TillCommissioningRefusal.fromWire(reason)) {
    TillCommissioningRefusal.notCommissioned => l10n.refusalTillNotCommissioned,
    TillCommissioningRefusal.outageCutoff => l10n.refusalTillOutageCutoff,
    TillCommissioningRefusal.enforceRefused => l10n.refusalTillEnforceRefused,
    TillCommissioningRefusal.enforceByCommand =>
      l10n.refusalTillEnforceByCommand,
    TillCommissioningRefusal.unknown => null,
  };
}
