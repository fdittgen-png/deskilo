// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a period of the books adds up, as the server answers it: what customers owed at the start, each movement and
// what they owe at the end, and the four checks beside it (entries in the books, provider money, the standing checks,
// what went out to the accountant). The app only reads the answer. A state, a reason or a part this build does not know
// is "not checked": it never reads as clean.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'period_check_vocabulary.dart';

export 'period_check_vocabulary.dart';

/// An amount at the start of the period, what moved it and what it is at the end, all in minor units.
class PeriodCheckBalance {
  const PeriodCheckBalance({
    required this.openingCents,
    required this.movements,
    required this.closingCents,
  });

  /// Reads the figures of [r]; every one of them must be there.
  factory PeriodCheckBalance.read(JsonReader r) {
    final moves = r.objectOrEmpty('movements');
    final reader = JsonReader(moves, context: '${r.context}.movements');
    return PeriodCheckBalance(
      openingCents: r.integer('opening_cents'),
      movements: [
        for (final key in moves.keys)
          if (reader.integer(key) case final cents when cents != 0)
            (move: PeriodCheckMove.of(key), cents: cents),
      ],
      closingCents: r.integer('closing_cents'),
    );
  }

  final int openingCents;

  /// The movements that are not 0, signed as they change the amount.
  final List<({PeriodCheckMove move, int cents})> movements;
  final int closingCents;

  /// Whether the start and the movements give the end.
  bool get addsUp =>
      movements.fold(openingCents, (sum, m) => sum + m.cents) == closingCents;

  /// Whether there is nothing to show.
  bool get isEmpty =>
      openingCents == 0 && closingCents == 0 && movements.isEmpty;
}

/// The table of one currency: what is owed, and the money received and not yet used, which is no debt.
class PeriodCheckCurrency {
  const PeriodCheckCurrency({
    required this.currency,
    required this.owed,
    required this.unspent,
  });

  final String currency;
  final PeriodCheckBalance owed;

  /// Null when the answer has no such line.
  final PeriodCheckBalance? unspent;
}

/// A receipt as a closed period keeps it, beside what the payments of its days come to.
typedef ClosedReceipt = ({
  DateTime from,
  DateTime to,
  int bookedCents,
  int paidCents,
});

/// One line of a part: a difference, or something known and correct.
class PeriodCheckFinding {
  const PeriodCheckFinding({
    required this.reason,
    this.documentId,
    this.number,
    this.customerId,
    this.paymentId,
    this.currency,
    this.amountCents,
    this.closingCents,
    this.block,
    this.subject,
    this.provider,
    this.reference,
    this.documents,
    this.at,
    this.closed,
    this.till,
    this.day,
    this.closeDay,
    this.lastDay,
    this.days,
    this.cashReason,
    this.name,
    this.waiting,
  });

  /// Reads one receipt that a closed period keeps although the payments of those days come to another amount. A line
  /// that lacks one of its figures is not understood.
  factory PeriodCheckFinding.closedReceipt(Object? raw) {
    final r = JsonReader.of(raw, context: 'period_check.closed_receipt');
    final from = r.dateTimeOrNull('period_from');
    final to = r.dateTimeOrNull('period_to');
    final booked = r.intOrNull('booked_cents');
    final paid = r.intOrNull('paid_cents');
    if (from == null || to == null || booked == null || paid == null) {
      return const PeriodCheckFinding(reason: PeriodCheckReason.unknown);
    }
    return PeriodCheckFinding(
      reason: PeriodCheckReason.closedReceipt,
      documentId: r.stringOrNull('document_id'),
      number: r.stringOrNull('number'),
      currency: r.stringOrNull('currency'),
      amountCents: booked - paid,
      at: r.dateTimeOrNull('day'),
      closed: (from: from, to: to, bookedCents: booked, paidCents: paid),
    );
  }

  /// Reads one line of [raw]. What a reason does not carry stays null; a credit's document is no invoice, so only its
  /// customer can be opened.
  factory PeriodCheckFinding.read(Object? raw) {
    final r = JsonReader.of(raw, context: 'period_check.finding');
    final reason = PeriodCheckReason.of(r.stringOrNull('reason'));
    String? text(String key) => switch (r.stringOrNull(key)) {
      null || '' => null,
      final value => value,
    };
    final number = text('number');
    final credit = r.stringOrNull('kind') == 'credit';
    // a VAT correction without a number belongs to a purchase, not to an invoice
    final purchase =
        reason == PeriodCheckReason.lateVatCorrection && number == null;
    return PeriodCheckFinding(
      reason: reason,
      documentId: credit || purchase ? null : text('document_id'),
      number: number,
      customerId: text('customer_id'),
      paymentId: text('payment_id'),
      currency: text('currency'),
      amountCents:
          r.intOrNull('difference_cents') ??
          r.intOrNull('tax_cents') ??
          r.intOrNull('amount_cents') ??
          r.intOrNull('total_cents'),
      closingCents: r.intOrNull('closing_cents'),
      block: r.stringOrNull('block') == null
          ? null
          : PeriodCheckBlock.of(r.stringOrNull('block')),
      subject: text('subject'),
      provider: text('provider'),
      reference: text('reference'),
      documents: r.intOrNull('documents') ?? r.intOrNull('count'),
      till: text('till'),
      day: r.dateTimeOrNull('day'),
      closeDay: r.dateTimeOrNull('close_day'),
      lastDay: r.dateTimeOrNull('last_day'),
      days: r.intOrNull('days'),
      cashReason: text('cash_reason'),
      name: text('name'),
      waiting: text('waiting') == null ? null : PeriodCheckWaiting.of(text('waiting')),
      at: r.dateTimeOrNull('changed_at') ?? r.dateTimeOrNull('started_at'),
    );
  }

  final PeriodCheckReason reason;

  /// The invoice or credit note this is about, when it can be opened.
  final String? documentId;
  final String? number;
  final String? customerId;
  final String? paymentId;
  final String? currency;

  /// What is missing, the tax or the amount of the payment, by the reason.
  final int? amountCents;

  /// For documents of another site: what they come to at the end.
  final int? closingCents;
  final PeriodCheckBlock? block;

  /// What a block or a standing check is about, as the server names it.
  final String? subject;
  final String? provider;
  final String? reference;

  /// How many documents, or sales at a till, one line stands for.
  final int? documents;

  /// The till a line is about, by its name.
  final String? till;

  /// The day of the sales at a till, and the day their session was closed when it is another one.
  final DateTime? day;
  final DateTime? closeDay;

  /// For card takings: the latest of the days from [day], and after how many days they are overdue.
  final DateTime? lastDay;
  final int? days;

  /// What sent money of the drawer to money in transit: the code of a cash reason with the [name] of the business's own
  /// one, or [waiting], the other cause.
  final String? cashReason;
  final String? name;
  final PeriodCheckWaiting? waiting;

  /// When the document was changed, or the payment started.
  final DateTime? at;

  /// The closed period a receipt stands in, what it holds and what the payments come to. Null for every other reason.
  final ClosedReceipt? closed;

  /// Whether this build knows what the line says: its reason, and for entries that are held up, by what.
  bool get understood =>
      reason != PeriodCheckReason.unknown &&
      !(reason == PeriodCheckReason.blocked &&
          (block ?? PeriodCheckBlock.unknown) == PeriodCheckBlock.unknown);
}

/// What one part of the check found.
class PeriodCheckSection {
  const PeriodCheckSection({
    required this.part,
    required this.state,
    this.differences = const [],
    this.known = const [],
    this.toClear = const [],
    this.currencies = const [],
    this.reconstructedBefore = false,
    this.shownUnderProvider = 0,
    this.notLogged = false,
    this.lastExportAt,
    this.code = '',
  });

  /// Reads [part] of the answer. A part that is missing, contradicts itself or names a reason this build does not know
  /// is not checked; what it does list is kept and shown.
  factory PeriodCheckSection.read(PeriodCheckPart part, JsonReader? r) {
    if (r == null) {
      return PeriodCheckSection(part: part, state: PeriodCheckState.unknown);
    }
    final wire = PeriodCheckState.of(r.stringOrNull('state'));
    final differences = [
      for (final d in r.list('differences')) PeriodCheckFinding.read(d),
    ];
    final known = [for (final k in r.list('known')) PeriodCheckFinding.read(k)];
    final currencies = [
      for (final c
          in r
              .list('currencies')
              .map((c) => JsonReader.of(c, context: 'period_check.currency')))
        PeriodCheckCurrency(
          currency: c.string('currency'),
          owed: PeriodCheckBalance.read(c),
          unspent: switch (c.objectOrNull('unspent')) {
            null => null,
            final u => PeriodCheckBalance.read(u),
          },
        ),
    ];
    final code = r.stringOr('code');
    // the server lists these beside its state, which stays "clean": the app counts them, because a person has to decide
    final closed = [
      for (final c in r.list('closed_receipts'))
        PeriodCheckFinding.closedReceipt(c),
    ];
    // The fees stand beside the state in the same way. An amount that is not in the books is a difference; what somebody
    // has to choose or to ask is none, and is listed apart.
    final fees = [for (final f in r.list('fees')) PeriodCheckFinding.read(f)];
    bool open(PeriodCheckFinding f) =>
        f.reason == PeriodCheckReason.feeKindMissing || f.reason == PeriodCheckReason.feeVatToCheck;
    final beside = [...closed, ...fees.where((f) => !open(f))];
    return PeriodCheckSection(
      part: part,
      state: _stateOf(wire, differences, known, currencies, beside),
      differences: [...differences, ...beside],
      known: known,
      toClear: [...fees.where(open)],
      currencies: currencies,
      reconstructedBefore: r.boolOr('reconstructed_before', fallback: false),
      notLogged:
          wire == PeriodCheckState.unknown && code == exportsNotLoggedCode,
      lastExportAt: r.dateTimeOrNull('last_export_at'),
      code: code,
    );
  }

  /// The code the exports part carries when the business keeps no log of what it hands out: a setting, no failure.
  static const String exportsNotLoggedCode = 'exports_not_logged';

  /// The state of a part from what it says ([wire]) and what it lists: "clean" with a difference, "differences" without
  /// one, an unknown reason or a table that does not add up without a difference is not checked. A clean part with
  /// [closed] receipts has differences.
  static PeriodCheckState _stateOf(
    PeriodCheckState wire,
    List<PeriodCheckFinding> differences,
    List<PeriodCheckFinding> known,
    List<PeriodCheckCurrency> currencies,
    List<PeriodCheckFinding> beside,
  ) {
    final unknown = [
      ...differences,
      ...known,
      ...beside,
    ].any((f) => !f.understood);
    final contradicts = (wire == PeriodCheckState.clean) != differences.isEmpty;
    final silent =
        wire == PeriodCheckState.clean &&
        currencies.any((c) => !c.owed.addsUp || !(c.unspent?.addsUp ?? true));
    if (unknown || contradicts || silent) return PeriodCheckState.unknown;
    return wire == PeriodCheckState.clean && beside.isNotEmpty
        ? PeriodCheckState.differences
        : wire;
  }

  final PeriodCheckPart part;
  final PeriodCheckState state;
  final List<PeriodCheckFinding> differences;

  /// What looks unusual and is right: shown apart, never counted.
  final List<PeriodCheckFinding> known;

  /// What a person has to choose or to ask: shown apart, never counted, and never called right.
  final List<PeriodCheckFinding> toClear;
  final List<PeriodCheckCurrency> currencies;

  /// Whether a figure before the first recorded change was worked out from the documents.
  final bool reconstructedBefore;

  /// How many differences of this part are listed under the provider money instead.
  final int shownUnderProvider;

  /// Whether the exports are unknown because the business keeps no log of them.
  final bool notLogged;
  final DateTime? lastExportAt;

  /// The server's code of a part it could not read, for the trace and the exported file.
  final String code;

  /// This part without the payments listed in [payments], which the provider part shows already.
  PeriodCheckSection withoutPayments(Set<String> payments) {
    final kept = [
      for (final d in differences)
        if (d.reason != PeriodCheckReason.capturedPaymentUncredited ||
            !payments.contains(d.subject))
          d,
    ];
    return PeriodCheckSection(
      part: part,
      state: state,
      differences: kept,
      known: known,
      toClear: toClear,
      currencies: currencies,
      reconstructedBefore: reconstructedBefore,
      shownUnderProvider: differences.length - kept.length,
      notLogged: notLogged,
      lastExportAt: lastExportAt,
      code: code,
    );
  }
}

/// How the whole check reads.
enum PeriodCheckVerdict {
  /// Every part is clean.
  clean,

  /// Everything that can be checked is clean; the business keeps no log of its exports, so that part has no answer.
  cleanExportsNotLogged,

  /// At least one difference, and every part was checked (or only the export log is missing).
  differences,

  /// At least one part has no answer.
  notChecked,
}

/// The check of one period, as read at one moment.
class PeriodCheck {
  const PeriodCheck({
    required this.workspaceId,
    required this.issuerSiteId,
    required this.from,
    required this.to,
    required this.state,
    required this.sections,
    required this.digest,
    required this.readAt,
    required this.answer,
  });

  /// Reads the server's answer. Without its period, its digest or its time nothing in it can be trusted: the read fails.
  factory PeriodCheck.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'period_check_v1');
    final sections = {
      for (final part in PeriodCheckPart.values)
        part: PeriodCheckSection.read(part, r.objectOrNull(part.name)),
    };
    final paid = {
      for (final d in sections[PeriodCheckPart.provider]!.differences)
        ?d.paymentId,
    };
    sections[PeriodCheckPart.checks] = sections[PeriodCheckPart.checks]!
        .withoutPayments(paid);
    final digest = r.string('digest');
    if (digest.isEmpty) {
      throw const FormatException('period_check_v1: no digest');
    }
    return PeriodCheck(
      workspaceId: r.string('workspace_id'),
      issuerSiteId: r.string('issuer_site_id'),
      from: DateTime.parse(r.string('from')),
      to: DateTime.parse(r.string('to')),
      state: PeriodCheckState.of(r.stringOrNull('state')),
      sections: [for (final part in PeriodCheckPart.values) sections[part]!],
      digest: digest,
      readAt: r.dateTime('read_at'),
      answer: r.json,
    );
  }

  final String workspaceId;
  final String issuerSiteId;
  final DateTime from;
  final DateTime to;

  /// What the server says of the whole; [verdict] also weighs what this build understood.
  final PeriodCheckState state;

  /// The five parts, in the order of [PeriodCheckPart].
  final List<PeriodCheckSection> sections;

  /// Names everything in the answer but the moment of reading: two checks with one digest say the same.
  final String digest;
  final DateTime readAt;

  /// The answer as it came, for the file that goes to the accountant.
  final Map<String, Object?> answer;

  /// The section of [part].
  PeriodCheckSection section(PeriodCheckPart part) => sections[part.index];

  /// How many differences are listed, each once.
  int get differenceCount =>
      sections.fold(0, (sum, s) => sum + s.differences.length);

  /// How the whole reads: clean only when all five parts are.
  PeriodCheckVerdict get verdict {
    if (sections.any(
      (s) => s.state == PeriodCheckState.unknown && !s.notLogged,
    )) {
      return PeriodCheckVerdict.notChecked;
    }
    if (sections.any((s) => s.state == PeriodCheckState.differences)) {
      return PeriodCheckVerdict.differences;
    }
    final notLogged = section(PeriodCheckPart.exports).notLogged;
    // the server's own word must agree with the parts, else something was not understood
    final expected = notLogged
        ? PeriodCheckState.unknown
        : PeriodCheckState.clean;
    if (state != expected) return PeriodCheckVerdict.notChecked;
    return notLogged
        ? PeriodCheckVerdict.cleanExportsNotLogged
        : PeriodCheckVerdict.clean;
  }
}

/// Reads the check of a period for one issuer.
abstract interface class PeriodCheckReader {
  /// The check of [from] to [to], both included, for the books of [issuerSiteId].
  Future<PeriodCheck> read(
    String workspaceId,
    String issuerSiteId,
    DateTime from,
    DateTime to,
  );
}
