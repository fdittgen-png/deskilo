// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one door for disposing of client records. What was chosen and confirmed is one intent with one request id: after
// an answer that did not come, the same list goes again under the same id and the server answers it as it did the first
// time. Whether something was done is never guessed: a refusal that follows a lost answer leaves the first one open.
import '../../../core/backend/sent_requests.dart';
import '../../../core/codes/dk_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/ids/request_id.dart';
import '../domain/client_record_disposal.dart';

/// The records a person chose and confirmed, once, with the request id they go under however often they are sent.
class DisposalIntent {
  DisposalIntent(Iterable<DueRecord> records) : records = List.unmodifiable(records);

  /// What was chosen, in the order it is sent: the server knows the list again by it.
  final List<DueRecord> records;
  final String requestId = newRequestId();
  final _sent = SentRequests();

  /// Whether an answer to it did not come, so that something may have been done.
  bool _unanswered = false;
}

/// Why nothing was disposed of.
enum DisposalRefusal {
  /// The person may not dispose of client records (any more).
  closed,

  /// The server did not take the list, or was stopped and undid everything.
  notDone,
}

/// What came of sending an intent.
sealed class DisposalSent {
  const DisposalSent();
}

/// The server answered what became of each record.
final class DisposalAnswered extends DisposalSent {
  const DisposalAnswered(this.answer);

  final DisposalAnswer answer;
}

/// Nothing was done.
final class DisposalRefused extends DisposalSent {
  const DisposalRefused(this.refusal);

  final DisposalRefusal refusal;
}

/// Nobody can say yet whether something was done: the same intent is sent again to learn it.
final class DisposalOpen extends DisposalSent {
  const DisposalOpen({this.closed = false});

  /// Whether the page was closed to the person since: the answer is no longer theirs to have.
  final bool closed;
}

/// Sends the disposals of the client records.
class ClientRecordDisposalCommands {
  const ClientRecordDisposalCommands(this._repository);

  final ClientRecordDisposalRepository _repository;

  /// Whether [error] says that the day asked about has passed by the clock of the business: midnight went by while the
  /// page stood open.
  static bool isDayOver(Object error) =>
      switch (appFailureFrom(error)) { Refusal(code: DkCode.dko01, details: 'day') => true, _ => false };

  /// Sends [intent], for the first time or again.
  Future<DisposalSent> run(String workspaceId, DisposalIntent intent) async {
    final outcome = intent._sent.read(
      intent.requestId,
      await runCommand(
        () => _repository.run(workspaceId, intent.records, requestId: intent.requestId),
        what: 'client records not disposed of',
      ),
    );
    switch (outcome) {
      case CommandDone(:final value):
        intent._unanswered = false;
        return DisposalAnswered(value);
      case CommandRefused(:final refusal):
        final closed = refusal.code == DkCode.dkn01;
        // this sending was refused; what an earlier one did is as open as before
        if (intent._unanswered) return DisposalOpen(closed: closed);
        return DisposalRefused(closed ? DisposalRefusal.closed : DisposalRefusal.notDone);
      case CommandUnreached(nothingDone: true):
        return const DisposalRefused(DisposalRefusal.notDone);
      case CommandUnreached() || CommandHeld():
        intent._unanswered = true;
        return const DisposalOpen();
    }
  }
}
