// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a visitor's calls leave the app. Every call of the visit passes here, and here alone it is decided that it may not change
// anything: the page's own places ask nobody. The server decides it again for itself, and for every call that comes another way.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' show AuthClientOptions, SupabaseClient;

import '../../codes/dk_code.dart';
import '../../trace/trace_logger.dart';
import 'look_visit.dart';

/// The refusals of this client and of the server, by the reason in their details.
abstract final class LookReason {
  /// A change, refused before it left.
  static const lookOnly = 'look_only';
  static const notListed = 'not_listed';
  static const busy = 'busy';
  static const visitOver = 'visit_over';
  static const notShown = 'not_shown';
  static const visitsUsed = 'visits_used';
  static const dayFull = 'day_full';
}

/// As many calls of one visit as the server answers at once.
@visibleForTesting
const lookCallsAtOnce = 3;

/// What the app asks by itself and only an account gets. Not sent, as the server would refuse each of them every time; nor are the
/// `sweep_` functions, the work the app does for a business as time passes.
const _neverAsked = {
  'business_moved_v1',
  'instance_responsibles',
  'my_personal_workspace_refs_v1',
  'submit_trace_report_v1',
};

/// How often a call is sent again that the server had no room for, and how long the first wait is.
const _tries = 6;
const _firstWait = Duration(milliseconds: 250);

/// Sends the calls of a visitor by [inner]: with the header that says what they look at, and without any account.
@visibleForTesting
class LookClient extends http.BaseClient {
  LookClient(this.inner, {required this.says, this.onEnd, this.pause = Future.delayed});

  final http.Client inner;

  /// What the header says.
  final String says;

  /// Told when the server says that the visit goes no further.
  final void Function(LookEnd why)? onEnd;

  /// Waits before a call is sent again.
  final Future<void> Function(Duration wait) pause;

  int _under = 0;
  final _waiting = <Completer<void>>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final refused = _refusedHere(request);
    if (refused != null) return _refusal(request, refused);
    // The made-up person behind the sight has no account here: the call carries the public key of the server and nothing else.
    final headers = request.headers;
    headers[lookHeader] = says;
    headers['Authorization'] = 'Bearer ${headers['apikey'] ?? ''}';
    await _room();
    try {
      return await _send(request);
    } finally {
      _under--;
      if (_waiting.isNotEmpty) _waiting.removeAt(0).complete();
    }
  }

  /// Why a [request] does not leave at all: it writes to a table, it asks a part of the server that knows no visitors, or it is one of
  /// [_neverAsked].
  static String? _refusedHere(http.BaseRequest request) {
    final path = request.url.path;
    final data = path.indexOf('/rest/v1/');
    if (data < 0) return LookReason.notListed;
    const functions = '/rest/v1/rpc/';
    final function = path.startsWith(functions, data);
    final name = function ? path.substring(data + functions.length) : '';
    if (name.startsWith('sweep_') || _neverAsked.contains(name)) return LookReason.notListed;
    return !function && request.method != 'GET' && request.method != 'HEAD' ? LookReason.lookOnly : null;
  }

  Future<void> _room() async {
    while (_under >= lookCallsAtOnce) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    _under++;
  }

  Future<http.StreamedResponse> _send(http.BaseRequest request) async {
    final body = await request.finalize().toBytes();
    for (var n = 1; ; n++) {
      final again = http.Request(request.method, request.url)
        ..headers.addAll(request.headers)
        ..bodyBytes = body
        ..followRedirects = false;
      final answer = await inner.send(again);
      if (!const {401, 403, 429}.contains(answer.statusCode)) return answer;
      final said = await answer.stream.toBytes();
      final reason = _reasonIn(said);
      if (reason == LookReason.busy && n < _tries) {
        await pause(_firstWait * n);
        continue;
      }
      if (reason == LookReason.visitOver) onEnd?.call(LookEnd.over);
      if (reason == LookReason.notShown) onEnd?.call(LookEnd.closed);
      return http.StreamedResponse(
        Stream.value(said),
        answer.statusCode,
        contentLength: said.length,
        request: request,
        headers: answer.headers,
        reasonPhrase: answer.reasonPhrase,
      );
    }
  }

  static String? _reasonIn(List<int> body) {
    try {
      final words = jsonDecode(utf8.decode(body));
      return words is Map && words['code'] == DkCode.dkr38 ? lookReasonOf(words['details'] as String?) : null;
    } on FormatException catch (e, st) {
      // the gateway in front of the server answered in words of its own: handed on as it is
      TraceLogger.instance.log(TraceLevel.debug, 'look', 'a refusal without a reason', error: e, stackTrace: st);
      return null;
    }
  }

  static http.StreamedResponse _refusal(http.BaseRequest request, String reason) {
    final body = utf8.encode(
      jsonEncode({
        'code': DkCode.dkr38,
        'message': 'a visitor looks and changes nothing',
        'details': jsonEncode({'reason': reason}),
      }),
    );
    return http.StreamedResponse(
      Stream.value(body),
      403,
      contentLength: body.length,
      request: request,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }

  @override
  void close() => inner.close();
}

/// The reason in the [details] of a refusal for visitors, or null.
String? lookReasonOf(String? details) => RegExp('"reason" *: *"([a-z_]+)"').firstMatch(details ?? '')?.group(1);

/// The client of a [visit] on the server at [origin]. Everything in the app that asks who is signed in gets the made-up person whose
/// sight the visitor has; the calls themselves go out without an account.
SupabaseClient lookSupabaseClient({
  required String origin,
  required String publicKey,
  required LookVisit visit,
  required http.Client transport,
  void Function(LookEnd why)? onEnd,
}) {
  final client = SupabaseClient(
    origin,
    publicKey,
    httpClient: LookClient(transport, says: visit.header, onEnd: onEnd),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  unawaited(client.auth.setInitialSession(jsonEncode(_sessionOf(visit))));
  return client;
}

/// The client of the page in front of the businesses: it reads the scenarios and begins a visit, and nothing else.
SupabaseClient lookDoorClient({required String origin, required String publicKey, required http.Client transport}) => SupabaseClient(
  origin,
  publicKey,
  httpClient: LookClient(transport, says: lookDoor),
  authOptions: const AuthClientOptions(autoRefreshToken: false),
);

/// How long the made-up sign-in outlives the visit: the server ends the visit, not this.
const _signInBeyond = Duration(days: 1);

/// Who the app takes the visitor for. No server gave this out and none takes it: [LookClient] never lets it leave.
Map<String, Object?> _sessionOf(LookVisit visit) {
  String part(Object? words) => base64Url.encode(utf8.encode(jsonEncode(words))).replaceAll('=', '');
  final ends = visit.endsAt.add(_signInBeyond).millisecondsSinceEpoch ~/ 1000;
  final claims = {'sub': visit.person, 'exp': ends, 'aal': 'aal1', 'session_id': visit.id};
  return {
    'access_token': '${part({'alg': 'none', 'typ': 'JWT'})}.${part(claims)}.${part('look')}',
    'token_type': 'bearer',
    'expires_in': null,
    'user': {
      'id': visit.person,
      'aud': 'look',
      'app_metadata': <String, Object?>{},
      'user_metadata': <String, Object?>{},
      'created_at': visit.endsAt.toIso8601String(),
    },
  };
}
