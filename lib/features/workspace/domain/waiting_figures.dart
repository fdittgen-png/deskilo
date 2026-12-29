// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What needs you in figures: how much waits at each source and since when, without the records themselves. The server of a
// business gives the figures of several sources in one read; where it cannot, a source makes the same figure of its own list.

/// How much waits at one source of What needs you, and what its lines say of it.
class WaitingFigure {
  const WaitingFigure({
    required this.count,
    this.since,
    this.due,
    this.waits = const {},
    this.document,
    this.days = const [],
    this.links = const [],
  });

  /// Nothing waits.
  static const none = WaitingFigure(count: 0);

  /// How many things wait.
  final int count;

  /// When the oldest of them began to wait; null where the source knows no such day.
  final DateTime? since;

  /// The first day or time one of them is due; null where none is.
  final DateTime? due;

  /// The things by their id with the time each began to wait, for a source whose things another line may name too.
  final Map<String, DateTime?> waits;

  /// The one invoice that waits, so that the line names it; null when none or several wait.
  final WaitingInvoice? document;

  /// The tasks by the day they are due, for a source whose reader decides which days have come.
  final List<WaitingDay> days;

  /// The links with other businesses that wait, for a source with a line for each.
  final List<WaitingLink> links;
}

/// A link with [business] that waits; [subject] is the id of the supplier or the customer it stands on.
typedef WaitingLink = ({String id, String subject, String business});

/// The tasks due on one day; [task] is the id of the task when the day has one only.
typedef WaitingDay = ({DateTime due, int count, String? task});

/// A single received invoice as a line names it; [type] is the document type its sender gave.
typedef WaitingInvoice = ({
  String id,
  String number,
  String sender,
  int grossMinor,
  String currency,
  String? dueOn,
  String type,
});

/// What the server said of the sources it was asked for: their figures, and those it could not read. A source in neither is
/// closed to this person there, so nothing of it waits for them.
typedef WaitingAnswer = ({Map<String, WaitingFigure> figures, Set<String> failed});

/// Reads the figures of a business.
abstract interface class WaitingFigures {
  /// Whether it is worth asking: false where the server is known to have no such read.
  bool get answers;

  /// The figures of [sources] in the business [workspaceId], or null when the server has no such read.
  Future<WaitingAnswer?> read(String workspaceId, Set<String> sources);
}

/// Where no server gives figures (the Demo): every source reads its own list.
class NoWaitingFigures implements WaitingFigures {
  const NoWaitingFigures();

  @override
  bool get answers => false;

  @override
  Future<WaitingAnswer?> read(String workspaceId, Set<String> sources) async => null;
}
