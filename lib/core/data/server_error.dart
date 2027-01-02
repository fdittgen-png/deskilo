// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, AuthRetryableFetchException, FunctionException, PostgrestException;

import '../failure/app_failure.dart';

/// #1233 — the ONE place that knows what a server error is made of.
///
/// `domain/` is meant to be pure Dart and `presentation/` is meant never
/// to see backend types, and eight files broke both rules for the same
/// small reason: they needed the server's own message out of a
/// `PostgrestException` or an `AuthException` in order to map it to
/// something a person can read.
///
/// That is an infrastructure detail with a one-line answer, so it lives
/// here and the layering lint can hold a zero baseline everywhere else.
/// Swapping Supabase for something else becomes an edit to this file
/// rather than a search across the feature tree.
/// The message the SERVER sent, or null when the failure did not come
/// from one — a socket that never connected, a parse that failed, a bug.
///
/// Callers map the message to their own wording; nobody outside this
/// file needs to know which class carried it.
String? serverErrorMessage(Object error) => switch (error) {
      PostgrestException(:final message) => message,
      AuthException(:final message) => message,
      // #4411 -- a refusal already converted at its boundary says the same.
      Refusal(:final message) => message,
      _ => null,
    };

/// True for an authentication failure: wrong credentials, an expired
/// session, a provider that declined.
bool isAuthError(Object error) => error is AuthException;

/// #1305 — the database's own error code (`42501` insufficient privilege,
/// `23505` unique violation…), or null when the failure did not come from
/// the database.
String? serverErrorCode(Object error) => switch (error) {
      PostgrestException(:final code) => code,
      Refusal(:final code) => code,
      TransportFailure(:final status?) => '$status',
      TransportFailure(:final code) => code,
      _ => null,
    };

/// The `detail` the database attached to its error, or null: where a
/// refusal carries what it refused over (#2571, a retention assessment).
String? serverErrorDetails(Object error) => switch (error) {
      PostgrestException(:final details) => details?.toString(),
      Refusal(:final details) => details,
      _ => null,
    };

final _requestId = RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$');

/// The number a server function named for its failure: the beginning of the request's id, under which its log line
/// stands. Null when it named none.
String? serverFailureNumber(Object error) => switch (error) {
      FunctionException(details: {'request_id': final String id}) when _requestId.hasMatch(id) => id.substring(0, 8),
      AppFailure(:final cause?) => serverFailureNumber(cause),
      _ => null,
    };

/// The `hint` the database attached to its error, or null: #3631, the day a timetable clash falls on.
String? serverErrorHint(Object error) => switch (error) {
      PostgrestException(:final hint) => hint?.toString(),
      // a failure converted at the boundary keeps the server's answer as its cause
      Refusal(:final cause?) => serverErrorHint(cause),
      _ => null,
    };

/// #1849 — an authentication failure that is only the network failing to
/// answer (the SDK's own retryable-fetch class), not a refusal.
bool isAuthTransportError(Object error) => error is AuthRetryableFetchException;

/// #1849 — the HTTP status an authentication failure carried, if any.
int? authStatusCode(Object error) =>
    error is AuthException ? int.tryParse(error.statusCode ?? '') : null;
