// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../codes/pg_code.dart';
import '../data/server_error.dart';

/// Why a network read failed, as far as the cache may care (#1849).
///
/// Only [transient] unavailability lets a read fall back to a stale entry.
/// A denial or revocation is not "offline", and a failure nobody classified
/// must not silently grant protected stale access — so it is not served
/// either.
enum ReadFailure {
  /// No network, a timeout, a gateway/server fault: try again later, and the
  /// last validated answer may stand in meanwhile (labelled stale).
  transient,

  /// The server refused: unauthenticated, expired, revoked, or not permitted.
  /// Whatever protected data this key held must not be shown again.
  denied,

  /// Anything else — a programming or contract fault. Surface it.
  other,
}

/// Whether the server says that THIS person may not read it, so that what a page showed before must go. A login that ran
/// out is not that: a device that wakes up after an hour asks with the old one, renews it and is answered again.
bool refusesTheReader(Object error) {
  if (classifyReadFailure(error) != ReadFailure.denied) return false;
  if (isAuthError(error)) return authStatusCode(error) == 403;
  return const {PgCode.insufficientPrivilege, '403'}.contains(serverErrorCode(error));
}

/// Which kind of failure [error] is, for the words a page says about it.
ReadFailure classifyReadFailure(Object error) {
  if (error is SocketException ||
      error is TimeoutException ||
      error is http.ClientException ||
      isAuthTransportError(error)) {
    return ReadFailure.transient;
  }
  if (isAuthError(error)) {
    final status = authStatusCode(error);
    return status == 401 || status == 403
        ? ReadFailure.denied
        : ReadFailure.other;
  }
  final code = serverErrorCode(error);
  if (code != null) {
    if (code == PgCode.insufficientPrivilege ||
        code == '401' ||
        code == '403' ||
        code == PgCode.pgrstJwtExpired ||
        code == PgCode.pgrstJwtInvalid) {
      return ReadFailure.denied;
    }
    // 5xx from the gateway or a database connection class (08xxx) or the
    // PostgREST connectivity family: the service is unavailable, not wrong.
    if (code.startsWith('5') ||
        code.startsWith('08') ||
        const {PgCode.pgrstNoConnection, PgCode.pgrstInternalConnection, PgCode.pgrstSchemaCacheConnection, PgCode.pgrstPoolTimeout}.contains(code)) {
      return ReadFailure.transient;
    }
  }
  return ReadFailure.other;
}

/// Whether [error] says that a read ran out of time: the server stopped it at its time limit, or the app stopped waiting.
bool readTookTooLong(Object error) => error is TimeoutException || serverErrorCode(error) == PgCode.queryCanceled;

/// A network answer that arrived intact but did not parse into the domain
/// value. Never cached, never marked fresh, never answered from stale: a
/// schema or contract failure must not hide behind an old copy.
class CachedReadInvalid implements Exception {
  const CachedReadInvalid(this.key, this.cause);
  final String key;
  final Object cause;

  @override
  String toString() => 'CachedReadInvalid($key)';
}
