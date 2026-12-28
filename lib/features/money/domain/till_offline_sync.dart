// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4941 -- sending the offline sales of one till session, and what came of it, session by session. Two sessions each have a sale 1
// and each their own missing numbers: an answer, a gap and a failure always belong to the session they were sent in. Only the
// sales of the batch sent are taken as answered; an answer about other sales moves nothing, and an answer that moves nothing stops
// the send of that session (the sales wait, under their request ids, for the next try).
import '../../../core/failure/app_failure.dart' show TypedRefusal;
import '../../../core/trace/trace_logger.dart';
import 'till_offline.dart';

/// What sending the sales of one session came to, or what the device still has to say about it: the server's answers, the sale
/// numbers it last found missing, why the send stopped, and how many sales still wait.
class OfflineSessionSync {
  const OfflineSessionSync({
    required this.sessionId,
    required this.offlineSince,
    this.results = const [],
    this.gaps = const [],
    this.failure,
    this.kept = 0,
  });

  final String sessionId;

  /// When the session went offline: how the till names it beside another one.
  final DateTime? offlineSince;
  final List<OfflineSaleResult> results;

  /// The sale numbers the server last found missing in this session.
  final List<int> gaps;

  /// Why the send of this session stopped, or null.
  final Object? failure;

  /// How many sales of this session still wait on the device.
  final int kept;

  int get acceptedCount => results.where((r) => r.accepted).length;
  List<OfflineSaleResult> get refused => [for (final r in results) if (!r.accepted) r];
  bool get clean => refused.isEmpty && gaps.isEmpty && failure == null && kept == 0;
}

/// The server answered a send of a session without a word about any sale of it: nothing moved, the sales wait for the next try.
final class OfflineSyncNoProgress implements TypedRefusal {
  const OfflineSyncNoProgress({required this.sent, required this.answers});

  final int sent;
  final int answers;

  @override
  String toString() => 'OfflineSyncNoProgress: $sent sales sent, $answers answers, none about them';
}

/// The sales and numbers of one till session on this device.
class OfflineLane {
  OfflineLane(this.sessionId);

  final String sessionId;
  int nextSeq = 1;
  DateTime? since;
  final List<OfflineSale> pending = [];

  // #4941 -- what the server answered and last found missing in this session, kept until it has been read
  final List<OfflineSaleResult> told = [];
  List<int> gaps = const [];
  DateTime? toldSince;

  /// What waits now, to be sent: a sale added later is not in it.
  OfflineLane toSend() => OfflineLane(sessionId)
    ..since = since
    ..pending.addAll(pending);

  bool get unread => told.isNotEmpty || gaps.isNotEmpty;

  OfflineSessionSync report({Object? failure}) => OfflineSessionSync(
    sessionId: sessionId,
    offlineSince: toldSince ?? since,
    results: List.unmodifiable(told),
    gaps: gaps,
    failure: failure,
    kept: pending.length,
  );
}

/// What a send of one session collected.
class OfflineLaneSend {
  final List<OfflineSaleResult> results = [];
  final Set<String> answered = {};

  /// The gaps of the last answer that moved something; null when none did.
  List<int>? gaps;
  Object? failure;
}

/// Sends the sales waiting in [lane], [batch] at a time and in order, until the server has answered every one or the send stops: a
/// failure, or an answer that names none of the sales sent ([OfflineSyncNoProgress]). Each call answers at least one sale, so
/// there are never more calls than sales. Never throws: why it stopped is the result's [OfflineLaneSend.failure].
Future<OfflineLaneSend> sendOfflineSession(
  TillOfflinePort port, {
  required String workspaceId,
  required OfflineLane lane,
  required int minorDigits,
  required int batch,
}) async {
  final out = OfflineLaneSend();
  final waiting = [...lane.pending];
  final since = lane.since!;
  try {
    while (waiting.isNotEmpty) {
      final sent = waiting.take(batch).toList();
      final ids = {for (final s in sent) s.requestId};
      final answer = await port.sync(workspaceId, sessionId: lane.sessionId, offlineSince: since, sales: sent, minorDigits: minorDigits);
      final mine = <String, OfflineSaleResult>{
        for (final r in answer.results)
          if (ids.contains(r.requestId)) r.requestId: r,
      };
      if (mine.isEmpty) throw OfflineSyncNoProgress(sent: sent.length, answers: answer.results.length);
      out.results.addAll(mine.values);
      out.answered.addAll(mine.keys);
      out.gaps = answer.gaps.toList()..sort();
      waiting.removeWhere((s) => mine.containsKey(s.requestId));
    }
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'the offline sales of a session could not be sent', error: e, stackTrace: st);
    out.failure = e;
  }
  return out;
}
