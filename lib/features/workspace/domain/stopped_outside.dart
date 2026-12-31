// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stopped halfway outside DesKilo and waits for a person: a card payment without an answer, an e-mail nobody knows the outcome
// of. Pure.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// So long a card payment or a signature may still be under way: the server's own limit, for the Demo, which has no server.
const stoppedAnswerAfter = Duration(minutes: 15);

/// The kinds of work that can stop outside, each a source of What needs you of its own. The name is what the server calls it.
enum StoppedSource { cardPayments, tillSignatures, invoiceMails, orderMails, classNotices, accountingTransfers }

/// What a row is within its source: asked for or without a known outcome, left by the sweep, or which document. The name is what
/// the server calls it; [unknown] is an outcome nobody knows, and also a word this app does not know yet.
enum StoppedKind { requested, unknown, left, invoice, reminder, order, notice, transfer }

/// One thing that stopped, or several of one cause.
class StoppedOutside {
  const StoppedOutside({
    required this.what,
    this.since,
    this.label = '',
    this.minor,
    this.currency = '',
    this.count = 1,
    this.target = '',
    this.id = '',
  });

  /// One row of `stopped_outside_v1`.
  factory StoppedOutside.fromJson(JsonReader r) => StoppedOutside(
    what: StoppedKind.values.asNameMap()[r.string('what')] ?? StoppedKind.unknown,
    since: r.dateTimeOrNull('since'),
    label: r.stringOr('label'),
    minor: r.intOrNull('minor'),
    currency: r.stringOr('currency'),
    count: r.integer('count'),
    target: r.stringOr('target'),
    id: r.stringOr('id'),
  );

  /// Which kind within its source: an invoice or a reminder, asked for or unknown.
  final StoppedKind what;

  /// When it was asked for, or when it failed.
  final DateTime? since;

  /// The number of the document; empty where there is none.
  final String label;

  /// The amount in the minor units of [currency]; null where there is none.
  final int? minor;
  final String currency;

  /// How many people or documents the line stands for.
  final int count;

  /// The record its page opens; empty where the page is a list.
  final String target;

  /// What stopped, by its id; empty for several of one cause.
  final String id;
}

/// A joined server that refused status messages for good. It names no person.
class RefusedStatuses {
  const RefusedStatuses({required this.id, required this.server, required this.count, required this.again, this.since, this.messages = const []});

  /// One row of `instance_refused_statuses_v1`.
  factory RefusedStatuses.fromJson(JsonReader r) => RefusedStatuses(
    id: r.string('id'),
    server: r.string('server'),
    count: r.integer('count'),
    again: r.isTrue('again'),
    since: r.dateTimeOrNull('since'),
    messages: r.strings('messages'),
  );

  final String id;

  /// The address of the server.
  final String server;
  final int count;

  /// Whether one of them is still within its time, so that the server can accept it.
  final bool again;
  final DateTime? since;

  /// The ids of the messages, so that settling them means the ones that were shown.
  final List<String> messages;
}

/// Refused messages that an operator settled with the operator of the other server: how many, the note, who and when.
class SettledStatuses {
  const SettledStatuses({required this.server, required this.count, required this.note, this.who, this.at});

  /// One row of `instance_settled_statuses_v1`.
  factory SettledStatuses.fromJson(JsonReader r) => SettledStatuses(
    server: r.string('server'),
    count: r.integer('count'),
    note: r.string('note'),
    who: r.stringOrNull('who'),
    at: r.dateTimeOrNull('at'),
  );

  /// The address of the server.
  final String server;
  final int count;

  /// With whom and how, in the words of the operator.
  final String note;

  /// The name of the operator; null once the account is gone.
  final String? who;
  final DateTime? at;
}

/// The longest note the server keeps about settled messages.
const settledNoteLength = 500;

/// The subject of a line about a server whose refused messages are all past their time, so that nothing can be sent again.
const refusedPastItsTime = 'refusedPastItsTime';

/// What sending again came to: how many went, and how many are past their time and stay as they are.
typedef StatusesAgain = ({int again, int late});

/// Reads what stopped outside, sends a refused status message again, and records that one was settled.
abstract interface class StoppedOutsideRepository {
  /// What waits in [source] of the business [workspaceId]; none where the server has no such read.
  Future<List<StoppedOutside>> of(String workspaceId, StoppedSource source);

  /// The joined servers that refused, for the operator; none where the server has no such read.
  Future<List<RefusedStatuses>> refused();

  /// Sends the refused messages for the server [id] again, the same ones.
  Future<StatusesAgain> sendAgain(String id);

  /// Records that [messages] were settled with the operator of the other server, with a [note] of with whom and how. Sends nothing.
  /// Answers how many it settled; one that was settled before keeps its note.
  Future<int> settle(List<String> messages, String note);

  /// What was settled last, the newest first, for the operator; none where the server has no such read.
  Future<List<SettledStatuses>> settled();
}
