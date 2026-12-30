// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:http/http.dart' as http;

import '../net/net_timeouts.dart';
import '../trace/timings/timing_hooks.dart';
import '../trace/timings/timing_recorder.dart' show TimingKind;
import 'business_date_gate.dart';
import 'own_writes.dart';

/// Never follow a redirect carrying any installation's key or bearer elsewhere.
class OriginOnlyClient extends http.BaseClient {
  OriginOnlyClient(this.origin, this.inner);
  final String origin;
  final http.Client inner;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request.url.origin != origin) {
      throw StateError('cross-origin request refused');
    }
    request.followRedirects = false;
    final date = holdForBusinessDate(request);
    return date == null ? _send(request) : date.then((_) => _send(request));
  }

  /// Sends a request that may leave now, and tells of it once it is answered.
  Future<http.StreamedResponse> _send(http.BaseRequest request) {
    final recorder = TimingHooks.recorder;
    final sent = recorder == null
        ? inner.send(request).timeout(NetTimeouts.request)
        : _timed(request, recorder.now());
    return ownWrites.tell(request.method, request.url, sent.then((answer) {
      hearBusinessDate(request, answer);
      return answer;
    }));
  }

  // #4731 T2: while form timings are on, how long the server took to answer (its headers), named by its function or table.
  Future<http.StreamedResponse> _timed(http.BaseRequest request, DateTime since) async {
    try {
      return await inner.send(request).timeout(NetTimeouts.request);
    } finally {
      TimingHooks.recorder?.span(TimingKind.rpc, timingCallName(request.url), since);
    }
  }

  @override
  void close() => inner.close();
}
