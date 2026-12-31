// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refusals of the quote commands, typed once for the quotes and for their deposits.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/customer_quote.dart';
import '../domain/quote_kept_by.dart';
import 'refusal_facts.dart';

/// Runs [body] and types the server's refusals by code: DKQ02 stale, DKQ03 state, DKQ06 and
/// DKI01 an incomplete quote (the detail names the facts), DKQ10 switched off,
/// DKQ13 a configured price that moved since the save, with both prices, DKN01 and DKQ07 not allowed,
/// DKQ17 a delivery charge where the charges are stopped (the detail names the line and the level).
/// [own] types what only one command is refused for, before the words every quote command shares.
Future<T> asQuoteRefusal<T>(
  Future<T> Function() body, {
  TypedRefusal? Function(String? code, Object? details)? own,
}) async {
  try {
    return await body();
  } on PostgrestException catch (e, st) {
    // trace-exempt: a refusal is rethrown typed with its cause and stack; a
    // failure that is not one passes through untouched.
    if (own?.call(e.code, e.details) case final refusal?) Error.throwWithStackTrace(refusal, st);
    final kind = switch (e.code) {
      DkCode.dkq02 => QuoteRefusalKind.stale,
      DkCode.dkq03 || DkCode.dkq05 => QuoteRefusalKind.state,
      DkCode.dkq04 => QuoteRefusalKind.expired,
      DkCode.dkq08 => QuoteRefusalKind.needsReview,
      DkCode.dkq26 => QuoteRefusalKind.kept,
      DkCode.dkq06 || DkCode.dki01 || DkCode.dkq17 => QuoteRefusalKind.incomplete,
      DkCode.dkq10 => QuoteRefusalKind.featureOff,
      DkCode.dkq13 => QuoteRefusalKind.pricesChanged,
      DkCode.dkn01 || DkCode.dkq07 || PgCode.invalidAuthorization => QuoteRefusalKind.notAllowed,
      _ => null,
    };
    if (kind == null) rethrow;
    final detail = e.details?.toString() ?? '';
    final facts = kind == QuoteRefusalKind.kept ? refusalFacts(e.details) : null;
    final kept = QuoteKeptBy.of(facts?.stringOrNull('reason'));
    Error.throwWithStackTrace(
      QuoteRefusal(
        kind,
        missing: detail.isEmpty || kind == QuoteRefusalKind.needsReview || kind == QuoteRefusalKind.kept
            ? const []
            : detail.split(','),
        detail: kind == QuoteRefusalKind.needsReview ? detail : '',
        kept: kept,
        keptId: switch (kept?.idKey) {
          final key? => facts?.stringOrNull(key),
          null => null,
        },
      ),
      st,
    );
  }
}
