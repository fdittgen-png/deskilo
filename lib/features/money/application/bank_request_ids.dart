// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The request ids of bank decisions that were sent and not answered yet. A
// decision tried again after a lost connection carries the id it had, so the
// server answers what it answered first instead of doing it twice.
import '../../../core/ids/request_id.dart';

/// One request id per decision, kept until the server answered it.
class BankRequestIds {
  BankRequestIds({this.newId = newRequestId});

  /// Makes a request id.
  final String Function() newId;

  final Map<String, String> _open = {};

  /// Sends what [content] says under its request id: a new one the first
  /// time, the same one while no answer came. An answer frees the content, so
  /// the same decision taken again later is a new one.
  Future<T> send<T>(String content, Future<T> Function(String requestId) request) async {
    final answer = await request(_open[content] ??= newId());
    _open.remove(content);
    return answer;
  }
}
