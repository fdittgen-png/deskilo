// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The writes this app sends, told once the server has answered. A page refreshes the lists it knows of; a figure nobody holds a
// list for hears here that its records may have changed, whichever page wrote them.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'business_date_gate.dart';
import 'server_reach.dart';

/// The writes of this process, for every client it has.
final ownWrites = OwnWrites();

/// The names of the writes answered from now on, for whoever keeps something they change.
final ownWritesProvider = Provider<Stream<String>>((ref) => ownWrites.answered);

/// Tells which functions were called and which tables were written.
class OwnWrites {
  final _answered = StreamController<String>.broadcast();

  /// Each call that may have written, by the name of its function or table. A read made by a function is among them: only who
  /// listens knows the functions that write.
  Stream<String> get answered => _answered.stream;

  /// Waits for the [answer] to a request and then tells its name. A request that failed is told too: it may have been saved
  /// although its answer did not come.
  Future<T> tell<T>(String method, Uri url, Future<T> answer) async {
    try {
      final got = await answer;
      serverReach.answered();
      return got;
    } on Object {
      serverReach.unsure();
      rethrow;
    } finally {
      if (method != 'GET' && method != 'HEAD' && url.pathSegments.isNotEmpty) _answered.add(url.pathSegments.last);
    }
  }
}

/// Sends as [inner] does and tells [ownWrites] of each write.
class OwnWritesClient extends http.BaseClient {
  OwnWritesClient(this.inner);

  /// The client that sends.
  final http.Client inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (holdForBusinessDate(request) case final date?) await date;
    final answer = await ownWrites.tell(request.method, request.url, inner.send(request));
    hearBusinessDate(request, answer);
    return answer;
  }

  @override
  void close() => inner.close();
}
