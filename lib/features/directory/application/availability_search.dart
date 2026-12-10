// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 slice 4 (ADR 0055, decisions 5 and 6) -- asks every host the same question at once, each within its own time
// bound, and returns what came back. A host that does not answer in time, fails, or has not answered when the person
// cancels is unreachable, and the search is incomplete; one slow host never holds the others. Nothing is inferred for
// a host that did not answer. The answers are the hosts' own; the searcher only says which outcome each one is.
import 'dart:async';

import '../../../core/trace/trace_logger.dart';
import '../domain/availability_answer.dart';
import '../domain/availability_outcome.dart';
import '../domain/public_workspace.dart';

/// Asks one host one question (the data client's `read`, bound to the host's origin and key).
typedef AvailabilityAsk = Future<AvailabilityAnswer> Function(
  PublicWorkspace host,
  AvailabilityQuestion question,
);

/// Lets the person stop a search; what came back until then is kept.
class AvailabilitySearchCancel {
  final _stopped = Completer<void>();

  bool get isCancelled => _stopped.isCompleted;

  void cancel() {
    if (!_stopped.isCompleted) _stopped.complete();
  }

  Future<void> get _whenCancelled => _stopped.future;
}

/// Searches [hosts] for one interval, resource type and party.
Future<AvailabilitySearchResult> searchAvailability({
  required List<PublicWorkspace> hosts,
  required DateTime from,
  required DateTime to,
  required String resource,
  required int partySize,
  required AvailabilityAsk ask,
  required DateTime Function() now,
  Duration perHost = const Duration(seconds: 12),
  AvailabilitySearchCancel? cancel,
}) async {
  final answers = <int, AvailabilityAnswer?>{};
  Future<void> askOne(int i) async {
    final host = hosts[i];
    try {
      answers[i] = await ask(
        host,
        AvailabilityQuestion(
          workspaceId: host.id,
          from: from,
          to: to,
          resource: resource,
          partySize: partySize,
        ),
      ).timeout(perHost);
    } on Object catch (e, st) {
      // Not an answer: the host stays unreachable, the others go on.
      TraceLogger.instance.warn(
        'availability_search',
        '${host.source} did not answer',
        error: e.runtimeType,
        stackTrace: st,
      );
      answers[i] = null;
    }
  }

  final all = Future.wait([for (var i = 0; i < hosts.length; i++) askOne(i)]);
  await Future.any([all, if (cancel != null) cancel._whenCancelled]);
  final at = now();
  final results = [
    for (var i = 0; i < hosts.length; i++)
      HostResult(
        source: hosts[i].source,
        workspaceId: hosts[i].id,
        outcome: hostOutcomeOf(answers[i], at),
        answer: answers[i],
      ),
  ];
  return AvailabilitySearchResult(
    hosts: results,
    incomplete: results.any((r) => r.outcome == HostOutcome.unreachable),
  );
}
