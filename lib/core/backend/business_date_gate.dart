// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A call that may write waits until the date of its test business is known. It stands where every call of the app leaves, because a
// form that forgot to ask would else save for the wrong day.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../failure/app_failure.dart';
import '../net/net_timeouts.dart';
import '../time/clock_doubt.dart';
import '../trace/trace_logger.dart';

/// The header by which a call says which date the person who made it had in view.
const clockHeader = 'x-deskilo-clock';

/// What the header says after the id of a test business whose date is not known yet. It never reaches the server.
const _unknown = '?';

/// The call that asks for the date itself.
const _asksForTheDate = 'workspace_clock_v1';

/// A call was not sent because the date of its test business is not known.
class BusinessDateUnknown implements TypedRefusal {
  const BusinessDateUnknown();

  @override
  String toString() => 'BusinessDateUnknown: not sent, the date of this test business is not known yet';
}

/// Under which name a zone keeps the business its calls are for.
const _businessOfCalls = #deskiloBusinessOfCalls;

/// The names by which a call or a row says its business.
const _businessNames = ['p_workspace_id', 'p_workspace', 'workspace_id'];

/// Makes [calls] for the business [businessId]: for a call that names only a booking or a visit, from a page that shows several
/// businesses. It then says the date of that business, not the one of the selected business.
Future<T> callsOfBusiness<T>(String businessId, Future<T> Function() calls) =>
    // awaited in here, because a call of the database is sent only once somebody waits for it
    runZoned(() async => await calls(), zoneValues: {_businessOfCalls: businessId});

/// The dates calls wait for, by business. A real business is never among them.
class BusinessDateGate {
  BusinessDateGate({this.patience = NetTimeouts.businessDate});

  /// How long a call waits for a date before it is given up.
  final Duration patience;

  final _waiting = <String, Completer<int?>>{};

  Set<String> _tests = const {};
  Future<int> Function(String businessId)? _read;

  /// The test businesses of the person, whichever is selected, and how the date of one is read, when a call to it is made. The
  /// answer is the revision; 0: it never had a date. Nobody signed in, or no test business: every call goes as it is.
  void know(Set<String> tests, Future<int> Function(String businessId)? read) {
    _tests = tests;
    _read = read;
  }

  /// The header of a call for [businessId] until its date is known.
  static String unknownHeader(String businessId) => '$businessId:$_unknown';

  /// The date of [businessId] is being read: calls that may write wait from now on.
  void ask(String businessId) {
    final known = _waiting[businessId];
    if (known == null || known.isCompleted) _waiting[businessId] = Completer<int?>()..future.ignore();
  }

  /// The date of [businessId] is known: the calls that waited go out with its [revision]; none: without the header.
  void known(String businessId, int revision) => _settle(businessId, (waiting) => waiting.complete(revision == 0 ? null : revision));

  /// The date of [businessId] cannot be read: the calls that waited, and those that come, are not sent.
  void unreadable(String businessId) => _settle(businessId, (waiting) => waiting.completeError(const BusinessDateUnknown()));

  void _settle(String businessId, void Function(Completer<int?> waiting) how) {
    ask(businessId);
    how(_waiting[businessId]!);
  }

  /// Gives a call its place in the queue: null when it may leave at once, as every call of a real business and every plain read may.
  /// Otherwise it ends once the date is known and the [headers] say it. A call for another business than the selected one says the date of
  /// its own; for a real one it says none.
  Future<void>? hold(String method, Uri url, Map<String, String> headers, {String Function()? body}) {
    if (_tests.isNotEmpty && _mayWrite(method, url)) {
      final of = _businessOf(url, body);
      if (of != null && !(headers[clockHeader]?.startsWith('$of:') ?? false)) {
        headers.remove(clockHeader);
        return _tests.contains(of) ? _dateOfOther(of, headers) : null;
      }
    }
    final said = headers[clockHeader];
    if (said == null || !said.endsWith(':$_unknown')) return null;
    if (!_mayWrite(method, url)) {
      headers.remove(clockHeader);
      return null;
    }
    return _date(said.substring(0, said.length - _unknown.length - 1), headers);
  }

  /// Whether a call may change something: a plain read may not, nor the question for the date.
  static bool _mayWrite(String method, Uri url) =>
      method != 'GET' && method != 'HEAD' && url.pathSegments.lastOrNull != _asksForTheDate;

  /// The business a call to the database is for: the one its page named, else the one its own words name; null: it says none.
  static String? _businessOf(Uri url, String Function()? body) {
    if (!url.path.contains('/rest/v1/')) return null; // the functions of the server read no date
    if (Zone.current[_businessOfCalls] case final String named) return named;
    for (final MapEntry(:key, :value) in url.queryParameters.entries) {
      if (_businessNames.contains(key) && value.startsWith('eq.')) return value.substring(3);
    }
    final Object? words;
    try {
      final said = body?.call() ?? '';
      if (said.isEmpty) return null;
      words = jsonDecode(said);
    } on FormatException catch (error, st) {
      // what is no list of values, a file for example, names no business; the call goes on as it is
      TraceLogger.instance.log(TraceLevel.debug, 'workspace', 'a call whose business cannot be read', error: error.message, stackTrace: st);
      return null;
    }
    final row = words is List ? words.firstOrNull : words;
    if (row is! Map) return null;
    for (final name in _businessNames) {
      if (row[name] case final String id) return id;
    }
    return null;
  }

  /// Puts the date of [businessId], which is not the selected business, on a call; one that cannot be read keeps the call here.
  Future<void> _dateOfOther(String businessId, Map<String, String> headers) async {
    final int revision;
    try {
      revision = await _read!(businessId).timeout(patience);
    } on Object catch (error, st) {
      TraceLogger.instance.warn('workspace', 'a call was not sent, the date of its business is not known', error: error, stackTrace: st);
      throw const BusinessDateUnknown();
    }
    if (revision > 0) headers[clockHeader] = '$businessId:$revision';
  }

  Future<void> _date(String businessId, Map<String, String> headers) async {
    final waiting = _waiting[businessId];
    if (waiting == null) throw const BusinessDateUnknown();
    final revision = await waiting.future.timeout(patience, onTimeout: () => throw const BusinessDateUnknown());
    if (revision == null) {
      headers.remove(clockHeader);
    } else {
      headers[clockHeader] = '$businessId:$revision';
    }
  }
}

/// Holds [request] as [BusinessDateGate.hold] does, by its own words.
Future<void>? holdForBusinessDate(http.BaseRequest request) => businessDateGate.hold(
  request.method, request.url, request.headers,
  body: request is http.Request ? () => request.body : null,
);

/// Notes that the server refused a [request] that said a date: that date is read again, whichever page made the call.
void hearBusinessDate(http.BaseRequest request, http.StreamedResponse answer) {
  if (answer.statusCode == 409 && request.headers.containsKey(clockHeader)) clockDoubts.value++;
}

/// The one gate of this process, for every client it has.
final businessDateGate = BusinessDateGate();
