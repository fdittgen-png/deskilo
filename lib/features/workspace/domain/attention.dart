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
  /// **Money that leaves.** A payment awaiting confirmation, a reminder
  /// due today under the rules. Delay costs the space cash, or costs
  /// the member an unfair reminder.
  money,

  /// **A person waiting.** A join request, a deletion request, a role
  /// change. Somebody is blocked on an answer.
  person,

  /// **A month that closes.** Members to invoice, once the month has
  /// ended. Costs nothing today and everything on the last day.
  month,

  /// **The instance.** A schema behind the app, a doctor finding. Rare,
  /// and an owner's decision.
  instance,

  /// **Configuration that is not doing what it says.** A capability
  /// switched on and held back by a missing prerequisite.
  configuration,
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
}

/// One line: who or what, the decision, and since when.
///
/// [subject] and [action] are keys the screen localizes — a verb for the
/// decision, never a noun-phrase status, because the line IS the button.
/// [waitingSince] is what the reader can check the ranking against; it
/// is also the tie-break.
class Attention {
  const Attention({
    required this.kind,
    required this.subject,
    required this.action,
    required this.waitingSince,
    this.count = 1,
    this.route,
    this.about,
  });

  final AttentionKind kind;
  final String subject;
  final AttentionAction action;
  final DateTime waitingSince;

  /// How many things this one line stands for — *issue for 7 members*.
  /// One line per decision, never one per row of data.
  final int count;

  /// Where the line opens, when it is not the action's usual screen.
  final String? route;

  /// #4825 -- what the decision is about, so its line names who, how much and when.
  final AttentionSubject? about;
}

/// #4825 -- who a decision is about, its amount (minor units) and its day, read off its event.
typedef AttentionSubject = ({String memberId, int? amountMinor, DateTime? on});

/// The lines in the order a person should meet them.
///
/// By what the delay costs, never by recency — and within a rank oldest
/// first, so a request that has waited three days outranks one that
/// arrived this morning. Ties after that keep their input order, which
/// makes the result stable rather than arbitrary.
List<Attention> rankAttention(Iterable<Attention> items) {
  final ranked = [...items]
    ..sort((a, b) {
    final byCost = a.kind.index.compareTo(b.kind.index);
    if (byCost != 0) return byCost;
    return a.waitingSince.compareTo(b.waitingSince);
  });
  return ranked;
}
