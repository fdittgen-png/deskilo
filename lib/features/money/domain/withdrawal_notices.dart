// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Withdrawing from a pass bought online: what applies to a purchase before and after the sale, the notice a person sent
// with what followed, and where both sides read and settle it. The server decides every rule and every amount; nothing
// here judges a period.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// Whether a notice can be sent for a purchase here: [open] until a day, [excepted] for one class on a fixed date, [none]
/// where the business's country has no recorded period. [unknown] answers a server that says nothing of it.
enum WithdrawalTermsState {
  open('open'),
  excepted('excepted'),
  none('none'),
  unknown('');

  const WithdrawalTermsState(this.wire);

  final String wire;

  static WithdrawalTermsState of(String? wire) =>
      values.where((s) => s != unknown && s.wire == wire).firstOrNull ?? unknown;
}

/// What applies to one purchase, with the last day a notice can be sent while [state] is open.
@immutable
final class WithdrawalTerms {
  const WithdrawalTerms(this.state, {this.until});

  /// The terms [r] names, or unknown where the server names none.
  factory WithdrawalTerms.fromReader(JsonReader? r) => r == null
      ? unnamed
      : WithdrawalTerms(WithdrawalTermsState.of(r.stringOrNull('state')), until: _day(r, 'until'));

  static const unnamed = WithdrawalTerms(WithdrawalTermsState.unknown);

  final WithdrawalTermsState state;
  final DateTime? until;
}

/// Where a notice stands: [toDecide] by a person of the business, [creditOpen] without its credit note, [refundOpen] with
/// the credited money still to be settled, [settled], or [declined]. [unknown] allows no action.
enum WithdrawalState {
  toDecide('to_decide'),
  creditOpen('credit_open'),
  refundOpen('refund_open'),
  settled('settled'),
  declined('declined'),
  unknown('');

  const WithdrawalState(this.wire);

  final String wire;

  static WithdrawalState of(String? wire) => values.where((s) => s != unknown && s.wire == wire).firstOrNull ?? unknown;
}

/// The last thing that happened to a notice; [other] is one this app says nothing more of.
enum WithdrawalStep {
  refunded('refunded'),
  keptAsCredit('kept_as_credit'),
  nothingDue('nothing_due'),
  released('released'),
  byHand('by_hand'),
  other('');

  const WithdrawalStep(this.wire);

  final String wire;

  static WithdrawalStep of(String? wire) => values.where((s) => s.wire == wire).firstOrNull ?? other;
}

/// Why a credit is still open: it [failed], a membership was used ([membershipUsed]), or part of the invoice was
/// [creditedBefore]; [none] where nothing is open or this app does not know the reason.
enum WithdrawalReason {
  failed('failed'),
  membershipUsed('membership_used'),
  creditedBefore('credited_before'),
  none('');

  const WithdrawalReason(this.wire);

  final String wire;

  static WithdrawalReason of(String? wire) => values.where((s) => s.wire == wire).firstOrNull ?? none;
}

/// The most characters of the person's own words in a notice, and of what the business tells them; the server refuses more.
const int withdrawalStatementMaxLength = 1000;
const int withdrawalNoteMaxLength = 200;

/// One notice as both sides read it: what was received and when, what went back and what is still open.
@immutable
final class WithdrawalNotice {
  const WithdrawalNotice({
    required this.id,
    required this.invoiceId,
    required this.pass,
    required this.number,
    required this.memberName,
    required this.receivedAt,
    required this.state,
    this.statement = '',
    this.givenBack = 0,
    this.used = 0,
    this.creditNumber = '',
    this.creditMinor,
    this.currency = '',
    this.lastStep = WithdrawalStep.other,
    this.reason = WithdrawalReason.none,
    this.note = '',
  });

  factory WithdrawalNotice.fromReader(JsonReader r) => WithdrawalNotice(
    id: r.string('id'),
    invoiceId: r.stringOr('invoice_id'),
    pass: r.stringOr('pass'),
    number: r.stringOr('number'),
    memberName: r.stringOr('member_name'),
    receivedAt: r.dateTime('received_at'),
    state: WithdrawalState.of(r.stringOrNull('state')),
    statement: r.stringOr('statement'),
    givenBack: r.intOrNull('given_back') ?? 0,
    used: r.intOrNull('used') ?? 0,
    creditNumber: r.stringOr('credit_number'),
    creditMinor: r.intOrNull('credit_minor'),
    currency: r.stringOr('currency'),
    lastStep: WithdrawalStep.of(r.stringOrNull('last_step')),
    reason: WithdrawalReason.of(r.stringOrNull('reason')),
    note: r.stringOr('note'),
  );

  final String id;
  final String invoiceId;
  final String pass;

  /// The number of the invoice the pass was sold with.
  final String number;
  final String memberName;
  final DateTime receivedAt;
  final WithdrawalState state;

  /// The person's own words, empty when they wrote none.
  final String statement;

  /// Booked classes cancelled whose session went back to the pass, and the sessions that stay used.
  final int givenBack;
  final int used;
  final String creditNumber;

  /// What the credit note covers, in minor units of [currency]; null while there is none.
  final int? creditMinor;
  final String currency;

  /// The last thing that happened, why a credit is open, and what the business wrote.
  final WithdrawalStep lastStep;
  final WithdrawalReason reason;
  final String note;

  /// Whether someone of the business still has something to do.
  bool get isOpen => state != WithdrawalState.settled && state != WithdrawalState.declined;
}

/// One pass the person bought online, with what applies to it and its notice once sent.
@immutable
final class BoughtPass {
  const BoughtPass({
    required this.purchaseId,
    required this.workspace,
    required this.seller,
    required this.pass,
    required this.number,
    required this.terms,
    required this.canSend,
    this.upcoming = 0,
    this.notice,
  });

  factory BoughtPass.fromReader(JsonReader r) {
    final notice = r.objectOrNull('notice');
    return BoughtPass(
      purchaseId: r.string('purchase_id'),
      workspace: r.string('workspace'),
      seller: r.stringOr('seller'),
      pass: r.stringOr('pass'),
      number: r.stringOr('number'),
      terms: WithdrawalTerms.fromReader(r.objectOrNull('terms')),
      canSend: r.boolOr('can_send', fallback: false),
      upcoming: r.intOrNull('upcoming') ?? 0,
      notice: notice == null ? null : WithdrawalNotice.fromReader(notice),
    );
  }

  final String purchaseId;
  final String workspace;
  final String seller;
  final String pass;
  final String number;
  final WithdrawalTerms terms;

  /// Whether the server takes a notice for it now.
  final bool canSend;

  /// Booked classes still to come that this pass pays for: a notice cancels them.
  final int upcoming;
  final WithdrawalNotice? notice;
}

/// What whoever manages the billing does with a notice; [noted] ones say why, and the person reads it. [credits] ones can
/// issue a credit note, so only a person who issues invoices as well does them.
enum WithdrawalAction {
  accept('accept', credits: true),
  decline('decline', noted: true),
  retry('retry', credits: true),
  byHand('by_hand', noted: true),
  refunded('refunded'),
  keptAsCredit('kept_as_credit');

  const WithdrawalAction(this.wire, {this.noted = false, this.credits = false});

  final String wire;
  final bool noted;
  final bool credits;

  /// The actions that apply where a notice stands, in the order they are offered.
  static List<WithdrawalAction> of(WithdrawalState state) => switch (state) {
    WithdrawalState.toDecide => const [accept, decline],
    WithdrawalState.creditOpen => const [retry, byHand],
    WithdrawalState.refundOpen => const [refunded, keptAsCredit],
    WithdrawalState.settled || WithdrawalState.declined || WithdrawalState.unknown => const [],
  };
}

/// Where the purchases and the notices are read and written: the server, or the Demo.
abstract interface class WithdrawalPort {
  /// The passes the signed-in person bought online, newest first; [workspace] null: in every business.
  Future<List<BoughtPass>> passes(String? workspace);

  /// Sends the notice for [purchase] with the person's own words; the same purchase again answers its one notice.
  Future<WithdrawalNotice> send(String workspace, {required String requestId, required String purchase, String statement});

  /// The notices [workspace] received, the open ones first.
  Future<List<WithdrawalNotice>> notices(String workspace);

  /// Does [action] with [notice]; refused where it does not apply.
  Future<void> settle(String workspace, {required String notice, required WithdrawalAction action, String note});
}

/// The calendar day [key] names (`YYYY-MM-DD`), null when there is none.
DateTime? _day(JsonReader r, String key) => DateTime.tryParse(r.stringOr(key));
