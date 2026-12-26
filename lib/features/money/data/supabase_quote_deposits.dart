// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposit of an accepted quote over the server's two commands. A refusal only a deposit has becomes a
// [QuoteDepositRefusal], every other one is typed as a quote's; a transport failure passes through untouched.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../domain/customer_quote.dart';
import '../domain/quote_deposit.dart';
import 'quote_refusals.dart';

class SupabaseQuoteDeposits implements QuoteDepositPort {
  const SupabaseQuoteDeposits(this._client);

  final SupabaseClient _client;

  @override
  Future<QuoteConversionPrep> prepare(
    String workspaceId,
    String quoteId, {
    required DepositAsk ask,
    required DateTime dueOn,
  }) async => QuoteConversionPrep.fromDepositJson(
    await _asRefusal(
      () => _client.rpc<Object?>(
        'prepare_quote_deposit_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_quote_id': quoteId,
          // exactly one of the two: the other stays null
          'p_percent': switch (ask) {
            DepositShare(:final percent) => percent,
            DepositAmount() => null,
          },
          'p_amount_minor': switch (ask) {
            DepositShare() => null,
            DepositAmount(:final cents) => cents,
          },
          'p_due_on': isoDay(dueOn),
        },
      ),
    ),
  );

  @override
  Future<QuoteConverted> issue(
    String workspaceId,
    String quoteId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async => QuoteConverted.fromJson(
    await _asRefusal(
      () => _client.rpc<Object?>(
        'issue_quote_deposit_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_quote_id': quoteId,
          'p_draft_revision': draftRevision,
          'p_request_id': requestId,
          'p_reviewed_digest': reviewedDigest,
        },
      ),
    ),
    context: 'issue_quote_deposit_v1',
  );

  /// Types what only a deposit is refused for, then what a quote is.
  Future<T> _asRefusal<T>(Future<T> Function() body) => asQuoteRefusal(() async {
    try {
      return await body();
    } on PostgrestException catch (e, st) {
      // trace-exempt: a refusal is rethrown typed with its stack; anything else passes through untouched
      final refusal = switch (e.code) {
        DkCode.dkq18 => const QuoteDepositRefusal(QuoteDepositRefusalKind.country),
        DkCode.dkq06 => _refusedAmount(e.details),
        _ => null,
      };
      if (refusal == null) rethrow;
      Error.throwWithStackTrace(refusal, st);
    }
  });

  /// The share or the amount that DKQ06 names in [details]; null when it names something else.
  static QuoteDepositRefusal? _refusedAmount(Object? details) {
    final Object? said;
    try {
      said = details is String ? jsonDecode(details) : details;
    } on FormatException {
      // trace-exempt: a detail that is no JSON names no field of the deposit; the refusal is then the quote's own
      return null;
    }
    if (said is! Map) return null;
    return switch (said['field']) {
      'percent' => const QuoteDepositRefusal(QuoteDepositRefusalKind.share),
      'amount' => QuoteDepositRefusal(
        QuoteDepositRefusalKind.amount,
        belowCents: switch (said['below']) {
          final num below => below.toInt(),
          _ => null,
        },
      ),
      _ => null,
    };
  }
}
