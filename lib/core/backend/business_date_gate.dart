// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A call that may write waits until the date of its test business is known. It stands where every call of the app leaves, because a
// form that forgot to ask would else save for the wrong day.
import 'dart:async';

import '../failure/app_failure.dart';
import '../net/net_timeouts.dart';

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

/// The dates calls wait for, by business. A real business is never among them.
class BusinessDateGate {
  BusinessDateGate({this.patience = NetTimeouts.businessDate});

  /// How long a call waits for a date before it is given up.
  final Duration patience;

  final _waiting = <String, Completer<int?>>{};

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
  /// Otherwise it ends once the date is known and the [headers] say it.
  Future<void>? hold(String method, Uri url, Map<String, String> headers) {
    final said = headers[clockHeader];
    if (said == null || !said.endsWith(':$_unknown')) return null;
    if (method == 'GET' || method == 'HEAD' || url.pathSegments.lastOrNull == _asksForTheDate) {
      headers.remove(clockHeader);
      return null;
    }
    return _date(said.substring(0, said.length - _unknown.length - 1), headers);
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

/// The one gate of this process, for every client it has.
final businessDateGate = BusinessDateGate();
