// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1247 — what needs a person, ranked by what the delay costs.
//
// `docs/ux/DECISION_SURFACE.md` is the design pass this implements, and
// its rule is the whole thing:
//
//   A line appears only when a person must decide or act. A number
//   nobody can act on is information, and information belongs to the
//   screen that owns it.
//
// `23 occupied · 4 free · 2 no-shows` is a lovely sentence and nothing
// in it is a decision. It stays on the plan. The inventory in that
// document put eight signals in and four out, and that ratio IS the
// design: a surface that ranks everything ranks nothing.
//
// This file is the ranking, as pure Dart. The screen that shows it
// feeds it from the providers that already compute each signal; nothing
// here fetches anything, so the order — the part somebody has to agree
// with — is exercised without pumping a widget.

/// What kind of thing is waiting, in the order the design ranks them.
///
/// The enum's ORDER is the ranking, so the comparison below cannot
/// drift from the document: moving a row means moving it here.
enum AttentionKind {
  /// **Money that leaves.** An expense to accept, a purchase document to
  /// approve, a refund to pay out. Somebody waits for the money, and a bill
  /// left lying costs more later.
  money,

  /// **Money that comes in.** A payment awaiting confirmation, a reminder
  /// due today under the rules, a bank movement to match, a class place
  /// nobody paid for. Delay costs the space cash, or costs the member an
  /// unfair reminder.
  moneyIn,

  /// **A person waiting.** A join request, a deletion request, a role
  /// change. Somebody is blocked on an answer.
  person,

  /// **Work that waits.** Goods to reorder, a count to approve or to make,
  /// a transfer to receive. Nobody is blocked on an answer yet, but the
  /// stock drifts from the truth while it waits, so it comes before the
  /// month that closes.
  work,

  /// **A month that closes.** Members to invoice, once the month has
  /// ended. Costs nothing today and everything on the last day.
  month,

  /// **The instance.** A schema behind the app, a doctor finding. Rare,
  /// and an owner's decision.
  instance,

  /// **Configuration that is not doing what it says.** A capability
  /// switched on and held back by a missing prerequisite.
  configuration,

  /// **Yours.** The person's own work in this business: a class place
  /// offered to them, a booking whose answer was lost, their documents to
  /// pay, message requests to answer, their assistant access ending. Last,
  /// because the business waits on none of it: what the person owes the
  /// business's work comes first, and a plain member, who owes it nothing,
  /// sees only this section.
  yours,
}

/// The verb a line asks for. The screen turns it into a sentence in the
/// reader's language (#2326) — these are keys, never printed.
enum AttentionAction {
  /// Answer a request waiting on this person; [Attention.subject] is the
  /// event type's wire name.
  decide,

  /// Admit people asking to join.
  admit,

  /// Issue the month's invoices.
  issue,

  /// #2332 — finish a required setup step; [Attention.subject] is the
  /// readiness section's code and [Attention.route] where it is set up.
  setUp,

  /// #2867 — take a step of the setup guide; [Attention.subject] is the
  /// step's id and [Attention.route] its screen.
  setUpStep,

  /// #2332 — switch on a prerequisite that switched-on features wait for;
  /// [Attention.subject] is that feature's name, [Attention.count] how
  /// many wait.
  unblock,

  /// #3850 — confirm the business's document language, which the server
  /// gave a business of a country with several shipped languages (0753).
  confirmLanguage,

  /// #3925 — look at the payments a provider reversed and correct the
  /// books; [Attention.count] how many wait.
  reviewReversals,

  /// An entry of the invoicing "To do" other than the month's invoices;
  /// [Attention.subject] is the entry's kind (`TodoKind`'s name, or
  /// `creditNotes` for the month's credit notes), [Attention.count] how many.
  invoicingTodo,

  /// Decide on purchase documents waiting for my approval.
  approvePurchases,

  /// Settle the class places nobody paid for yet; [Attention.count] how many
  /// and [Attention.owed] what they owe together.
  settleClassPlaces,

  /// Look at the settlement reports a provider sent that were kept for
  /// review.
  reviewSettlements,

  /// Match or reject the supplier e-invoices received.
  reviewEInvoices,

  /// Take over the invoices linked businesses sent; [Attention.document] names the one, when it is one.
  takeOverInvoices,

  /// Say of [Attention.count] customers whether they buy as a consumer or as a professional.
  sayCustomerKinds,

  /// Match an invoice that stayed open though a payment was recorded for it; [Attention.number] is the invoice and
  /// [Attention.subject] why the payment did not reach it.
  matchLeftOpen,

  /// Match the bank movements still waiting for a person.
  matchBankLines,

  /// File the VAT returns saved and not filed.
  fileVatReturns,

  /// Sign in again to the accounting connections that stopped delivering.
  reconnectAccounting,

  /// Order the goods at or below their reorder point.
  reorderStock,

  /// Apply or reject the stock counts recorded and waiting for approval.
  approveStockCounts,

  /// Make the cycle counts that are due or overdue.
  makeStockCounts,

  /// Find somebody for the sessions an absence left without a teacher.
  staffSessions,

  /// Receive the transfers on their way.
  receiveTransfers,

  /// Answer the data-subject requests addressed to the business.
  answerRightsRequests,

  /// Confirm or refuse what other businesses asked to link.
  answerLinkRequests,

  /// Take somebody out of a WhatsApp group that is no longer meant for them; [Attention.leaver] says whom and out of which.
  takeOutOfGroup,

  /// Agree to a connection with a business on another server, or to its new keys.
  agreeToOtherServer,

  /// Look at a message to a business on another server that did not arrive.
  checkOtherServerMessage,

  /// Ask a business that says it moved for its new invitation; [Attention.business] and [Attention.address] say who and where.
  askMovedPartner,

  /// Invite a business on another server again, because the keys of the connection are not on this one.
  invitePartnerAgain,

  /// Answer whether the old records of the business, which has moved, may be deleted on this server.
  answerOldRecords,

  /// Confirm or decline an order a business on another server sent; [Attention.business] names it.
  answerOtherServerOrder,

  /// Look at an order between two servers about which the two may not agree; [Attention.business] names the other side.
  checkOtherServerOrder,

  /// Confirm or set up to where changes of the orders with a linked business are taken over; [Attention.business] names it.
  setLinkLimit,

  /// Record what the terminal said about a card payment without an answer; [Attention.owed] is its amount.
  answerCardPayment,

  /// Look at a sale whose signature got no answer.
  checkSaleSignature,

  /// Say whether an e-mail arrived; [Attention.subject] is what it carried and [Attention.number] names the document.
  sayWhetherMailArrived,

  /// Tell people yourself what a notice did not, about a class, a pass or a room; [Attention.count] how many.
  tellClassYourself,

  /// Deliver again the documents the accounting refused, or may not have right; [Attention.number] names the one, when it is one.
  deliverToAccountingAgain,

  /// Ask the operator of a joined server that refused status messages; [Attention.business] is its address.
  askServerOperator,

  /// Renew my assistant access before it ends.
  renewAssistantAccess,

  /// Take the class places offered to me before their offer lapses.
  takeOfferedPlaces,

  /// Look again at my bookings whose answer this device never read.
  checkLostBookings,

  /// Pay my documents of this business that are still to pay.
  payMyDocuments,

  /// Accept or ignore the first messages of people outside my reach.
  answerMessageRequests,

  /// A part of the list could not be read: the row names the part
  /// ([Attention.subject] is the source's id) and a tap reads it again. It
  /// is not work, and it stands in the list so that a failed read is never
  /// taken for "nothing needs you".
  retryRead,
}

/// Who a line is, whatever builds it: the source that gave it, the kind of
/// work and the record it is about. The row key, and what two copies of the
/// same line share.
typedef AttentionId = ({String source, String kind, String record});

/// One line: who or what, the decision, and since when.
///
/// [subject] and [action] are keys the screen localizes — a verb for the
/// decision, never a noun-phrase status, because the line IS the button.
/// [waitingSince] is what the reader can check the ranking against; it
/// is also the tie-break. Built by the attention sources of the features
/// and read by the attention screen and the Overview.
class Attention {
  const Attention({
    required this.kind,
    required this.subject,
    required this.action,
    this.waitingSince,
    this.count = 1,
    this.route,
    this.about,
    this.source = '',
    this.record,
    this.dueOn,
    this.waits = const {},
    this.owed,
    this.document,
    this.leaver,
    this.business = '',
    this.address = '',
    this.number = '',
    this.done,
  });

  /// A row saying that the source [sourceId] could not be read, with a
  /// retry: the list shows what the other sources gave beside it.
  const Attention.unread(String sourceId)
    : this(
        kind: AttentionKind.instance,
        subject: sourceId,
        action: AttentionAction.retryRead,
        source: sourceId,
      );

  final AttentionKind kind;
  final String subject;
  final AttentionAction action;

  /// Since when the oldest thing behind the line has waited; null when
  /// that is not known, and then the line says nothing about its age
  /// rather than pretending it started today.
  final DateTime? waitingSince;

  /// How many things this one line stands for — *issue for 7 members*.
  /// One line per decision, never one per row of data.
  final int count;

  /// Where the line opens, when it is not the action's usual screen.
  final String? route;

  /// #4825 -- what the decision is about, so its line names who, how much and when.
  final AttentionSubject? about;

  /// The id of the source that gave the line (empty for a line built by
  /// hand, as a test does).
  final String source;

  /// The record a line about one thing is about; null for a line that
  /// stands for a whole kind of work, whose [subject] then names it.
  final String? record;

  /// The day by which the work is due, when it has one: a line past it
  /// comes first in its rank.
  final DateTime? dueOn;

  /// The things the line stands for, by identity (`member:<id>`), each with
  /// since when it waits. Two lines that name the same thing are one piece
  /// of work said twice; [withoutDoubles] keeps one of them. Empty for a
  /// line whose things have no identity another line could share.
  final Map<String, DateTime?> waits;

  /// What the things the line counts owe together, for a line that says a sum
  /// beside its number; null for every other line.
  final AttentionSum? owed;

  /// The one invoice or credit note the line is about, so that it names it; null for every other line.
  final AttentionDocument? document;

  /// The one person who is to be taken out of a group; null for every other line.
  final AttentionLeaver? leaver;

  /// Where a business on another server says it is now, to be read; empty for every other line.
  final String address;

  /// The linked business, or the one on another server whose order the line is about; empty for every other line.
  final String business;

  /// The number of the document that stopped outside DesKilo, or of the invoice a payment left open; empty for every other
  /// line.
  final String number;

  /// Says that the work of the line is done, for a line the person ends here with one tap; null for a line that ends elsewhere.
  final Future<void> Function()? done;

  /// The stable identity of this line: its row key, and what tells two
  /// copies of it apart from two different lines.
  AttentionId get id =>
      (source: source, kind: action.name, record: record ?? subject);

  /// This line without the things in [shown], which another line already
  /// says: null when nothing is left, else the line counting only what is
  /// left, its age the oldest of those.
  Attention? without(Set<String> shown) {
    final left = {
      for (final e in waits.entries)
        if (!shown.contains(e.key)) e.key: e.value,
    };
    if (left.length == waits.length) return this;
    if (left.isEmpty) return null;
    return Attention(
      kind: kind,
      subject: subject,
      action: action,
      waitingSince: oldestOf(left.values),
      count: left.length,
      route: route,
      about: about,
      source: source,
      record: record,
      dueOn: dueOn,
      waits: left,
      // owed is left out: it is the sum of all the things, no longer of these
    );
  }
}

/// The earliest of [times] that is known, or null when none is: the age of
/// a line that stands for several things.
DateTime? oldestOf(Iterable<DateTime?> times) {
  DateTime? oldest;
  for (final t in times) {
    if (t != null && (oldest == null || t.isBefore(oldest))) oldest = t;
  }
  return oldest;
}

/// [lines] with each thing said once. A line about fewer things is the more
/// precise one and keeps them (a join request's own decision, before the
/// count of people asking to join); a line that stands for several loses
/// the ones already said, counting only the rest, and goes when none is
/// left. Lines keep their order.
List<Attention> withoutDoubles(List<Attention> lines) {
  final order =
      [
        for (final (i, l) in lines.indexed)
          if (l.waits.isNotEmpty) i,
      ]..sort((a, b) {
        final bySize = lines[a].waits.length.compareTo(lines[b].waits.length);
        return bySize != 0 ? bySize : a.compareTo(b);
      });
  final shown = <String>{};
  final kept = <int, Attention?>{};
  for (final i in order) {
    final line = lines[i].without(shown);
    kept[i] = line;
    if (line != null) shown.addAll(line.waits.keys);
  }
  return [
    for (final (i, l) in lines.indexed)
      if (!kept.containsKey(i)) l else ?kept[i],
  ];
}

/// #4825 -- who a decision is about, its amount (minor units), its day and what it is for (a service, a place; empty where
/// it names none), read off its event.
typedef AttentionSubject = ({String memberId, int? amountMinor, DateTime? on, String what});

/// An amount a line says, in the minor units of its [currency].
typedef AttentionSum = ({int minor, String currency});

/// A document another business sent: its number, who sent it, what it comes to, when it is due and whether it is a credit note.
typedef AttentionDocument = ({String number, String sender, AttentionSum total, DateTime? dueOn, bool isCredit});

/// The lines in the order a person should meet them.
///
/// By what the delay costs, never by recency — and within a rank a line
/// past its due day first, then by due day, then oldest first, so a request
/// that has waited three days outranks one that arrived this morning. A line
/// whose age is not known comes after those whose age is. A part that could
/// not be read heads the list, so nobody takes the rest for everything. Ties
/// keep their input order, which makes the result stable rather than
/// arbitrary.
List<Attention> rankAttention(Iterable<Attention> items) {
  final ranked = [...items]
    ..sort((a, b) {
      final byRead = _unreadFirst(a).compareTo(_unreadFirst(b));
      if (byRead != 0) return byRead;
      final byCost = a.kind.index.compareTo(b.kind.index);
      if (byCost != 0) return byCost;
      final byDue = _knownFirst(a.dueOn, b.dueOn);
      if (byDue != 0) return byDue;
      return _knownFirst(a.waitingSince, b.waitingSince);
    });
  return ranked;
}

int _unreadFirst(Attention a) => a.action == AttentionAction.retryRead ? 0 : 1;

/// The lines of [lines] that are work: every line but a part that could not
/// be read. Their number is the count the menu entry, the screen's summary
/// and the Overview's "All (n)" carry, so the three always agree.
List<Attention> workLinesOf(Iterable<Attention> lines) => [
  for (final line in lines)
    if (line.action != AttentionAction.retryRead) line,
];

/// The rows saying that a part of the list could not be read: they stand
/// above every heading of the screen, since they belong to no kind of work.
List<Attention> unreadPartsOf(Iterable<Attention> lines) => [
  for (final line in lines)
    if (line.action == AttentionAction.retryRead) line,
];

/// The work of ranked [lines] under its kinds, in the rank's order: each
/// kind that has a line, with its lines in the order they came. The screen
/// draws one heading per entry.
List<(AttentionKind, List<Attention>)> attentionByKind(
  Iterable<Attention> lines,
) {
  final byKind = <AttentionKind, List<Attention>>{};
  for (final line in workLinesOf(lines)) {
    (byKind[line.kind] ??= []).add(line);
  }
  // By the enum's order, which is the rank, whatever order the lines came in.
  return [
    for (final kind in AttentionKind.values)
      if (byKind[kind] case final kindLines?) (kind, kindLines),
  ];
}

/// Earlier first, and a known time before an unknown one; two unknown
/// times are a tie.
int _knownFirst(DateTime? a, DateTime? b) => switch ((a, b)) {
  (final a?, final b?) => a.compareTo(b),
  (_?, null) => -1,
  (null, _?) => 1,
  (null, null) => 0,
};

/// Somebody who said that they are in the WhatsApp group [group] that is no longer meant for them; [place] is the class, course or
/// activity they have no place in any more, where that is why.
typedef AttentionLeaver = ({String memberId, String group, String? place});
