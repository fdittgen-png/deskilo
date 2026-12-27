// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/codes/dk_code.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/provider_fees.dart';

/// What came of a choice: it was [saved], or its day reaches books closed up to [closedTo] (null when the server did not say
/// the day in a form this build reads).
typedef ProviderFeeAnswer = ({bool saved, DateTime? closedTo});

/// Sends how the fee of a provider is taxed. One instance belongs to one open form: the same choice sent again, because its
/// answer was lost, is the same request, and is kept once.
class ProviderFeeCommands {
  ProviderFeeCommands(this._repository);

  final ProviderFeeRepository _repository;
  final _intent = SameIntent();

  /// Chooses [kind] for [provider] from the day [from] on. A closed day is an answer; every other failure is thrown.
  Future<ProviderFeeAnswer> choose(
    String workspaceId, {
    required PaymentProvider provider,
    required ProviderFeeKind kind,
    required DateTime from,
  }) async {
    try {
      await _repository.choose(
        workspaceId,
        provider: provider,
        kind: kind,
        from: from,
        requestId: _intent.idFor('${provider.name} ${kind.name} ${from.toIso8601String()}'),
      );
      return (saved: true, closedTo: null);
    } on Refusal catch (e, st) {
      if (e.code != DkCode.dkb08) rethrow;
      TraceLogger.instance.log(TraceLevel.info, 'money', 'a fee choice reaches closed books', error: e, stackTrace: st);
      return (saved: false, closedTo: _closedTo(e.details));
    }
  }

  /// The last closed day that [details] of a refusal names; null when they hold none.
  static DateTime? _closedTo(String? details) {
    if (details == null) return null;
    try {
      return JsonReader.of(jsonDecode(details), context: 'provider fee refusal').dateTimeOrNull('day');
    } on Object catch (e, st) {
      // a detail that is not our JSON names no day: the form then says it without one
      TraceLogger.instance.log(
        TraceLevel.debug,
        'money',
        'the detail of a fee refusal was not read',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }
}
