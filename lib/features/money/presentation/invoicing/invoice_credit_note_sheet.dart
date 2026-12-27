// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The credit note of an issued standalone invoice, in two steps. First per line
// the quantity to credit, never above what the live credit notes left of it, the
// reason and where the goods go. Then the check: the amounts the server answers,
// without which nothing can be issued. A lost answer is first looked for by its
// request id; until it is known a new send is the same attempt, which the server
// answers with the credit note already made: it never credits twice. Every bound
// checked here is checked again by the server.
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/credit_note_choices.dart';
import '../../application/issue_credit_note.dart';
import '../../domain/invoice_line_text.dart';
import '../../domain/standalone_invoice.dart';
import '../../providers/money_providers.dart';
import '../../providers/outstanding_attempts.dart';
import '../../providers/standalone_invoice_providers.dart';
import '../report_strings_l10n.dart';
import '../standalone/line_unit_text.dart';
import '../widgets/command_unknown_dialog.dart';
import '../widgets/linked_delivery.dart';
import 'credit_note_check_view.dart';
import 'credit_note_choice_fields.dart';
import 'credit_note_held.dart';
import 'credit_note_words.dart';

final _quantityChars = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];

/// [quantity] of [line] with its unit.
String _withUnit(AppLocalizations l10n, CreditableLine line, String quantity) {
  final c = line.line.commercial! as CommercialLineV1;
  final unit = lineUnitName(
    l10n,
    code: c.unit.code,
    label: c.unit.label.isEmpty ? null : c.unit.label,
  );
  return '$quantity $unit';
}

/// What is left of [line], with its unit.
String _leftText(AppLocalizations l10n, CreditableLine line) =>
    _withUnit(l10n, line, line.left.text);

String? _quantityError(
  AppLocalizations l10n,
  CreditableLine line,
  String text,
) => switch (creditQuantityProblem(line, text)) {
  CreditQuantityProblem.malformed ||
  CreditQuantityProblem.notPositive => l10n.invoiceCreditNoteQuantityInvalid,
  CreditQuantityProblem.overLeft => l10n.invoiceCreditNoteAtMost(
    _leftText(l10n, line),
  ),
  null => null,
};

/// The credit note of [invoice], against the [invoices] already read: what was
/// entered, the figures of the check, and the attempt whose answer did not come,
/// sent again as it was. The line [wholeLineId], when named, starts with
/// everything left of it; the others start empty. With [whole] every line starts
/// with everything left of it.
class InvoiceCreditNoteSheet {
  InvoiceCreditNoteSheet(
    BuildContext context,
    this.invoice,
    Iterable<Invoice> invoices, {
    String? wholeLineId,
    bool whole = false,
  }) : l10n = context.l10n,
       lines = creditableLines(invoice, invoices),
       _navigator = Navigator.of(context, rootNavigator: true),
       // not through a widget's own ref: the opener may be gone by now, as the sheet of a booking just cancelled is
       _outstanding = ProviderScope.containerOf(context, listen: false).read(outstandingCreditNotesProvider) {
    _typed = {for (final l in lines) l.lineId: whole || l.lineId == wholeLineId ? l.left.text : ''};
  }

  /// Opens both steps. The page that asked for the credit note may be built
  /// again under an open step (the window changes size), so nothing after the
  /// opening goes through that page.
  final NavigatorState _navigator;

  /// The scope of the step that is open, for its reads and its messages.
  late WidgetRef _step;

  final Invoice invoice;
  final AppLocalizations l10n;
  final List<CreditableLine> lines;
  CreditNoteChoices choices = CreditNoteChoices();

  /// What was typed per line, kept while the person goes back and forth.
  late Map<String, String> _typed;
  late FormControllers _fields;

  /// The lines asked for, once the first step is complete.
  List<({String lineId, String quantity})> _asked = const [];

  /// The figures shown in the check; null when they could not be read again.
  CreditNotePreview? _figures;

  /// The figures shown last for these entries, kept while they cannot be read.
  CreditNotePreview? _lastShown;

  /// The attempt made of the shown entries: a retry sends it again under its
  /// own request id. New entries make a new one.
  CreditNoteAttempt? _attempt;

  /// Whether the answer to [_attempt] is not known yet.
  bool _unknown = false;

  /// Whether the server is being asked: the entries rest until it answered.
  bool _asking = false;

  /// The credit notes whose answer is outstanding, this one among them from
  /// the moment it is sent until its outcome is known.
  final OutstandingAttempts<OutstandingCreditNote> _outstanding;

  /// Whether the check was left to change the entries.
  bool _change = false;

  /// The key of the person's own reason among the fields.
  static const _note = 'note';

  /// The commands of the open step.
  CreditNoteIssuance get _issuance => _step.read(creditNoteIssuanceProvider);

  /// Whether a line is about goods.
  bool get _hasGoods => lines.any(
    (l) => (l.line.commercial! as CommercialLineV1).supply == CommercialSupply.goods,
  );

  /// Opens the steps: answers whether a credit note was issued. One whose
  /// answer is outstanding is opened at its check, as it was sent.
  Future<bool> show() async {
    if (_outstanding[invoice.id] case final sent?) {
      _attempt = sent.attempt;
      _asked = sent.attempt.lines;
      _figures = sent.figures;
      choices = sent.choices;
      _straight = sent.straight;
      _unknown = true;
      return _showCheck();
    }
    do {
      _change = false;
      if (!await _showEntries() || !_navigator.mounted) return false;
      if (await _showCheck()) return true;
    } while (_change && _navigator.mounted);
    return false;
  }

  /// Opens the [step] of this task with a scope of its own.
  Future<bool> _open(AppFormSheet step) => showScopedFormSheet(_navigator.context, (ref) {
    _step = ref;
    return step;
  });

  /// The first step; true when it is complete and its figures are read.
  Future<bool> _showEntries() {
    final fields = _fields = FormControllers({..._typed, _note: choices.note});
    return _open(
      AppFormSheet(
        title: l10n.invoiceCreditNoteTitle(invoice.number),
        submitLabel: l10n.creditCheckAction,
        submitKey: const ValueKey('invoice-credit-check'),
        onDispose: fields.dispose,
        validate: validate,
        onSubmit: () => _whileAsking(_toCheck),
        builder: (context, refresh) => [
          CreditNoteHeld(
            held: _asking,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: build(context, refresh),
            ),
          ),
        ],
      ),
    );
  }

  /// The second step; true when the credit note is issued.
  Future<bool> _showCheck() => _open(
    AppFormSheet(
      title: l10n.creditCheckTitle(invoice.number),
      submitLabel: l10n.invoiceCreditNoteSubmit,
      submitKey: const ValueKey('invoice-credit-submit'),
      onSubmit: () => _whileAsking(submit),
      builder: _buildCheck,
    ),
  );

  /// What is wrong with the entries, by field.
  Map<String, String> validate() {
    choices.note = _fields[_note].text;
    final missing = choices.problems(withGoods: _hasGoods);
    return {
      for (final l in lines)
        l.lineId: ?_quantityError(l10n, l, _fields[l.lineId].text),
      if (missing.contains(CreditNoteChoiceProblem.reason))
        creditReasonField: l10n.tillDrawerEntryReasonMissing,
      if (missing.contains(CreditNoteChoiceProblem.note))
        creditNoteField: l10n.creditReasonNoteMissing,
      if (missing.contains(CreditNoteChoiceProblem.place))
        creditPlaceField: l10n.stockRequiredPlace,
    };
  }

  /// Runs [ask] with the entries at rest, from before its first wait until its
  /// answer is there.
  Future<String?> _whileAsking(Future<String?> Function() ask) async {
    if (_asking) return null;
    _asking = true;
    try {
      return await ask();
    } finally {
      _asking = false;
    }
  }

  /// Takes the entries and reads their figures: null leads to the check.
  Future<String?> _toCheck() async {
    _typed = {for (final l in lines) l.lineId: _fields[l.lineId].text};
    final asked = creditNoteRequest(lines, _typed);
    if (asked == null) return l10n.invoiceCreditNoteNothing;
    _asked = asked;
    _attempt = null;
    _figures = _lastShown = null;
    return _readFigures();
  }

  /// Where the goods go; null without goods.
  CreditNoteGoods? get _goods => _hasGoods ? choices.goods : null;

  /// Reads the figures of the entries into [_figures]; the sentence to show
  /// when there are none.
  Future<String?> _readFigures() async {
    _lastShown = _figures ?? _lastShown;
    final outcome = await _issuance.preview(
      workspaceId: invoice.workspaceId,
      invoiceId: invoice.id,
      lines: _asked,
      goods: _goods,
    );
    switch (outcome) {
      case CommandDone(:final value):
        _figures = value;
        return null;
      case CommandRefused(:final refusal):
        _figures = null;
        return creditNoteRefusalText(l10n, refusal);
      case CommandHeld() || CommandUnreached():
        _figures = null;
        return l10n.creditCheckFailed;
    }
  }

  /// Issues what is shown. The figures are read once more first: when they are
  /// no longer the shown ones, the new ones are shown and nothing is issued. They
  /// are said to have changed only when they differ from those shown last.
  /// Nothing is sent once another account is signed in than the one that opened it.
  Future<String?> submit() async {
    if (!_outstanding.isSignedIn(_step)) return l10n.payBackAccountUnconfirmed;
    // What was shown when Issue was pressed is what is sent.
    final attempt = _attempt ??= CreditNoteAttempt(
      workspaceId: invoice.workspaceId,
      invoiceId: invoice.id,
      requestId: newRequestId(),
      lines: List.unmodifiable(_asked),
      reason: choices.reasonText,
      goods: _goods,
    );
    if (!_unknown) {
      final shown = _figures;
      final problem = await _readFigures();
      if (problem != null) return problem;
      if (_figures != shown) {
        return _figures == _lastShown ? l10n.creditCheckAgain : l10n.creditCheckChanged;
      }
      if (!_step.context.mounted) return null;
      if (!_outstanding.isSignedIn(_step)) return l10n.payBackAccountUnconfirmed;
    }
    _delivery = LinkedDeliveryRun(_step, _step.context, _straight, invoice.workspaceId);
    _outstanding[invoice.id] = (attempt: attempt, figures: _figures, choices: choices, straight: _straight);
    final outcome = await _settle(attempt, await _issuance.issue(attempt));
    if (outcome == null) {
      _unknown = true;
      return l10n.invoiceCreditNoteUnknown;
    }
    return _arrive(outcome);
  }

  /// A lost answer is looked for by its request id: the outcome, or null
  /// while it is still not known. After a server that stopped there is nothing
  /// to look for.
  Future<CommandOutcome<StandaloneIssued>?> _settle(
    CreditNoteAttempt attempt,
    CommandOutcome<StandaloneIssued> outcome,
  ) async {
    if (outcome is! CommandUnreached<StandaloneIssued> || outcome.nothingDone) return outcome;
    final context = _step.context;
    if (!context.mounted) return null;
    var current = outcome;
    return showCommandUnknownDialog<CommandOutcome<StandaloneIssued>>(
      context,
      body: l10n.invoiceCreditNoteUnknown,
      check: () async {
        final looked = await _issuance.look(attempt, current);
        if (looked case final CommandUnreached<StandaloneIssued> still) {
          current = still;
          return null;
        }
        return looked;
      },
    );
  }

  /// Where a known answer leads: the credit note named, or the refusal in
  /// words beside figures read afresh (null closes the sheet). A server that
  /// stopped leaves the check as it is, and Issue sends the same attempt again.
  Future<String?> _arrive(CommandOutcome<StandaloneIssued> outcome) async {
    switch (outcome) {
      case CommandDone(:final value):
        _outstanding.remove(invoice.id);
        unawaited(_delivery?.deliver({invoice.memberId: value.invoiceId}));
        final context = _step.context;
        if (context.mounted) {
          _step.invalidate(invoicesProvider);
          AppSnack.success(
            context,
            value.number == null
                ? l10n.invoiceCreditNoteIssuedFound
                : l10n.invoiceCreditNoteIssued(value.number!),
          );
        }
        return null;
      case CommandRefused(:final refusal):
        TraceLogger.instance.error(
          'money',
          'credit note refused',
          error: refusal,
        );
        _outstanding.remove(invoice.id);
        _unknown = false;
        if (_step.context.mounted) await _readFigures();
        return creditNoteRefusalText(l10n, refusal);
      case CommandUnreached(nothingDone: true):
        _outstanding.remove(invoice.id);
        _unknown = false;
        return l10n.failureServerTooSlow;
      case CommandHeld() || CommandUnreached():
        _unknown = true;
        return l10n.invoiceCreditNoteUnknown;
    }
  }

  /// Whether the credit note goes straight to a linked customer, and the delivery of the last press of Issue.
  late LinkedDeliveryChoice _straight = LinkedDeliveryChoice(credits: invoice.id);
  LinkedDeliveryRun? _delivery;

  /// Fills every line with what is left of it.
  void _creditAll(VoidCallback refresh) {
    for (final l in lines) {
      _fields[l.lineId].text = l.left.text;
    }
    refresh();
  }

  /// The first step's fields.
  List<Widget> build(BuildContext context, VoidCallback refresh) {
    final words = reportStringsFor(context);
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(l10n.invoiceCreditNoteIntro)),
          HelpDot(
            l10n.invoiceCreditNoteAction,
            anchor: MoneyHelpAnchor.moneyInvoiceCreditNote,
          ),
        ],
      ),
      const FormGap(),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const ValueKey('invoice-credit-all'),
          onPressed: () => _creditAll(refresh),
          child: Text(l10n.invoiceCreditNoteAll),
        ),
      ),
      const FormGap(),
      for (final l in lines) ...[
        AppTextField(
          key: ValueKey('invoice-credit-qty-${l.lineId}'),
          controller: _fields[l.lineId],
          fieldKey: l.lineId,
          label: l10n.invoiceCreditNoteLineLabel(
            invoiceLineText(words, l.line, period: invoice.period),
            _leftText(l10n, l),
          ),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: _quantityChars,
        ),
        const FormGap(),
      ],
      CreditReasonFields(
        choices: choices,
        note: _fields[_note],
        // recorder-key-exempt: repaints the form; the choices inside carry their keys
        onChanged: refresh,
      ),
      if (_hasGoods) ...[
        const FormGap(),
        CreditGoodsFields(
          workspaceId: invoice.workspaceId,
          choices: choices,
          // recorder-key-exempt: repaints the form; the choices inside carry their keys
          onChanged: refresh,
        ),
      ],
    ];
  }

  /// The check: what is credited and its figures, and the way back to change it
  /// while no answer is outstanding.
  List<Widget> _buildCheck(BuildContext context, VoidCallback refresh) => [
    CreditNoteHeld(
      held: _asking,
      staysOpen: true,
      child: CreditNoteCheckView(
        lines: _creditedWords(context),
        reason: creditNoteReasonText(l10n, choices.reasonText),
        goods: _goodsWords(),
        figures: _figures,
      ),
    ),
    LinkedDeliveryLine(
      workspaceId: invoice.workspaceId, memberId: invoice.memberId, choice: _straight, enabled: !_asking && !_unknown),
    if (!_unknown) ...[
      const FormGap(),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const ValueKey('invoice-credit-change'),
          onPressed: _asking ? null : () => _backToEntries(context),
          child: Text(l10n.creditCheckChange),
        ),
      ),
    ],
  ];

  /// Leaves the check for the entries, never while an answer is outstanding.
  void _backToEntries(BuildContext context) {
    if (_asking || _unknown) return;
    _change = true;
    Navigator.of(context).pop(false);
  }

  /// Each credited line with its quantity and unit.
  List<String> _creditedWords(BuildContext context) {
    final words = reportStringsFor(context);
    final byId = {for (final l in lines) l.lineId: l};
    return [
      for (final a in _asked)
        if (byId[a.lineId] case final l?)
          l10n.labelWithValue(
            invoiceLineText(words, l.line, period: invoice.period),
            _withUnit(l10n, l, a.quantity),
          ),
    ];
  }

  /// Where the goods go, when goods that left the stock are credited.
  String? _goodsWords() {
    final figures = _figures;
    if (figures == null || !figures.hasGoods) return null;
    return switch (choices.goodsTo) {
      CreditGoodsTo.customer => l10n.creditCheckGoodsKept,
      CreditGoodsTo.origin => l10n.creditCheckGoodsBack(
        figures.goodsPlaces.map((p) => p.name).join(', '),
      ),
      CreditGoodsTo.place => l10n.creditCheckGoodsTo(choices.placeName),
    };
  }
}
