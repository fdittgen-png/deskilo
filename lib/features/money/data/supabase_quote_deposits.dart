// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposit of an accepted quote over the server's two commands. A refusal only a deposit has becomes a
// [QuoteDepositRefusal], every other one is typed as a quote's; a transport failure passes through untouched.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../domain/customer_quote.dart';
import 'order_refusals.dart';
import 'quote_refusals.dart';
import 'refusal_facts.dart';

class SupabaseQuoteDeposits implements QuoteDepositPort {
  const SupabaseQuoteDeposits(this._client) : _ofOrder = false;

  /// The same two commands of a confirmed order, with or without a quote behind it.
  const SupabaseQuoteDeposits.ofOrder(this._client) : _ofOrder = true;

  final SupabaseClient _client;
  final bool _ofOrder;

  /// The parameter that names the document.
  String get _document => _ofOrder ? 'p_order_id' : 'p_quote_id';

  @override
  Future<QuoteConversionPrep> prepare(
    String workspaceId,
    String quoteId, {
    required DepositAsk ask,
    required DateTime dueOn,
  }) async => QuoteConversionPrep.fromDepositJson(
    await _asRefusal(
      () => _client.rpc<Object?>(
        _ofOrder ? 'prepare_order_deposit_v1' : 'prepare_quote_deposit_v1',
        params: {
          'p_workspace_id': workspaceId,
          _document: quoteId,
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
        _ofOrder ? 'issue_order_deposit_v1' : 'issue_quote_deposit_v1',
        params: {
          'p_workspace_id': workspaceId,
          _document: quoteId,
          'p_draft_revision': draftRevision,
          'p_request_id': requestId,
          'p_reviewed_digest': reviewedDigest,
        },
      ),
    ),
    context: 'issue_quote_deposit_v1',
  );

  /// Types what only a deposit is refused for, then what a quote is.
  Future<T> _asRefusal<T>(Future<T> Function() body) => asQuoteRefusal(
    body,
    own: (code, details) => switch (code) {
      DkCode.dkq18 => QuoteDepositRefusal(refusalFacts(details)?.stringOrNull('reason') == 'received_only'
          ? QuoteDepositRefusalKind.receivedOnly
          : QuoteDepositRefusalKind.country),
      DkCode.dkq06 => _refusedAmount(details),
      DkCode.dkq23 => unpaidDepositRefusal(refusalFacts(details)),
      _ => null,
    },
  );

  /// The share or the amount that DKQ06 names in [details]; null when it names something else.
  static QuoteDepositRefusal? _refusedAmount(Object? details) {
    final said = refusalFacts(details);
    return switch (said?.stringOrNull('field')) {
      'percent' => const QuoteDepositRefusal(QuoteDepositRefusalKind.share),
      'amount' => QuoteDepositRefusal(QuoteDepositRefusalKind.amount, belowCents: said?.numOrNull('below')?.toInt()),
      _ => null,
    };
  }
}
