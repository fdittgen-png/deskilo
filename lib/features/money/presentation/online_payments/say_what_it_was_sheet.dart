// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form in which a person says what one refund, dispute or fee of a payment provider was.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/payment_reversals.dart';
import '../../domain/reported_payment.dart';
import '../../providers/payment_reversals_provider.dart';
import 'payment_record_words.dart';

/// Asks what [record] of [payment] was; answers what was saved, or null when the person closed the form.
Future<AdjustmentStatement?> showSayWhatItWas(
  BuildContext context, {
  required String workspaceId,
  required ReportedPayment payment,
  required PaymentAdjustment record,
}) async {
  final form = _Answer(record);
  final l10n = context.l10n;
  final saved = await showScopedFormSheet(context, (ref) => AppFormSheet(
      title: l10n.payRecordFormTitle,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('pay-record-save'),
      onDispose: form._fields.dispose,
      validate: () => form._errors(l10n),
      onSubmit: () async {
        final statement = form._statement;
        final said = await sayWhatRecordWas(
          ref, workspaceId: workspaceId, intentId: payment.id, record: form.record, statement: statement,
        );
        // the form shows the record as it is now, and keeps what was typed
        form.record = said.record;
        if (said.ended == SayingEnded.saved) form.said = statement;
        if (said.ended == SayingEnded.documentGone) form.creditNoteId = form.refundId = null;
        return switch (said.ended) {
          SayingEnded.saved => null,
          SayingEnded.changedMeanwhile => l10n.payRecordChanged(recordStateWord(l10n, said.record)),
          SayingEnded.documentGone => l10n.payRecordDocumentGone,
          SayingEnded.unanswered => l10n.payRecordNotCertain,
          SayingEnded.refused => switch (said.refusal) {
            final refusal? => knownRefusalText(l10n, refusal) ?? l10n.payRecordRefused,
            null => l10n.payRecordRefused,
          },
        };
      },
      builder: (context, refresh) => form.fields(context, refresh, (workspaceId: workspaceId, intentId: payment.id)),
    ),
  );
  return saved ? form.said : null;
}

/// The one field that is typed.
const _sentence = 'sentence';

/// What is typed and chosen while the form is open.
class _Answer {
  _Answer(this.record)
    // a fee is proposed as one; everything else starts without a choice
    : what = record.kind == AdjustmentKind.fee ? AdjustmentWhat.fee : null;

  /// The record as it was last read: the provider may change it while the form is open.
  PaymentAdjustment record;
  AdjustmentWhat? what;
  String? creditNoteId;
  String? refundId;
  OwesAgain? owes;
  final _fields = FormControllers(const {_sentence: ''});

  /// What was saved.
  AdjustmentStatement? said;

  /// The answer as it stands in the form.
  AdjustmentStatement get _statement => AdjustmentStatement(
    what: what,
    creditNoteId: creditNoteId,
    refundId: refundId,
    sentence: _fields[_sentence].text,
    owes: AdjustmentStatement.asksOwes(record, what) ? owes : null,
  );

  /// The sentence under each field that still needs something.
  FieldErrors _errors(AppLocalizations l10n) => {
    for (final gap in _statement.gapsFor(record))
      gap.name: switch (gap) {
        StatementGap.what => l10n.payRecordGapWhat,
        StatementGap.creditNote => l10n.payRecordGapCreditNote,
        StatementGap.refund => l10n.payRecordGapRefund,
        StatementGap.sentence => l10n.payRecordGapSentence,
        StatementGap.owes => l10n.payRecordGapOwes,
      },
  };

  /// The fields, drawn again after each choice; [payments] names the payment whose credit notes and refunds are offered.
  List<Widget> fields(BuildContext context, VoidCallback refresh, ({String workspaceId, String intentId}) payments) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final gaps = _errors(l10n);
    void set(VoidCallback change) {
      change();
      refresh();
    }

    return [
      Row(
        children: [
          Expanded(
            child: Text(
              [recordKindWord(l10n, record.kind), recordAmountWord(l10n, format, record), recordStateWord(l10n, record)].join(' · '),
              key: const ValueKey('pay-record-now'),
            ),
          ),
          HelpDot(l10n.helpTopicReportedPayments, anchor: MoneyHelpAnchor.moneyPaymentsSayWhat),
        ],
      ),
      const FormGap(),
      AppRadioRows<AdjustmentWhat?>(
        key: const ValueKey('pay-record-what'),
        selected: what,
        onSelected: (v) => set(() => what = v),
        rows: [
          for (final (value, words) in [
            (AdjustmentWhat.creditNote, l10n.payRecordChooseCreditNote),
            (AdjustmentWhat.refund, l10n.payRecordChooseRefund),
            (AdjustmentWhat.fee, l10n.payRecordFee),
            (AdjustmentWhat.words, l10n.payRecordChooseWords),
          ])
            AppRadioRow(value: value, key: ValueKey('pay-record-what-${value.wire}'), title: Text(words)),
        ],
      ),
      _FieldError('what', gaps),
      if (what == AdjustmentWhat.creditNote || what == AdjustmentWhat.refund)
        _Documents(
          payment: payments,
          of: what!,
          chosen: what == AdjustmentWhat.refund ? refundId : creditNoteId,
          onChosen: (id) => set(() => what == AdjustmentWhat.refund ? refundId = id : creditNoteId = id),
        ),
      _FieldError(what == AdjustmentWhat.refund ? 'refund' : 'creditNote', gaps),
      if (what == AdjustmentWhat.words) ...[
        const FormGap(),
        AppTextField(
          controller: _fields[_sentence],
          key: const ValueKey('pay-record-sentence'),
          fieldKey: _sentence,
          label: l10n.payRecordSentence,
          maxLines: 3,
        ),
      ],
      if (AdjustmentStatement.asksOwes(record, what)) ...[
        const FormGap(),
        FormSection(
          title: l10n.payRecordOwesQuestion,
          children: [
            Text(l10n.payRecordOwesHint),
            AppRadioRows<OwesAgain?>(
              key: const ValueKey('pay-record-owes'),
              selected: owes,
              onSelected: (v) => set(() => owes = v),
              rows: [
                for (final (value, words) in [
                  (OwesAgain.yes, l10n.payRecordOwesYes),
                  (OwesAgain.no, l10n.payRecordOwesNo),
                  (OwesAgain.undecided, l10n.payRecordOwesOpen),
                ])
                  AppRadioRow(value: value, key: ValueKey('pay-record-owes-${value.name}'), title: Text(words)),
              ],
            ),
            _FieldError('owes', gaps),
          ],
        ),
      ],
    ];
  }
}

/// The credit notes or the recorded refunds of the customer to choose from, or what to do when there is none. The read
/// of the one [payment] carries them.
class _Documents extends ConsumerWidget {
  const _Documents({required this.payment, required this.of, required this.chosen, required this.onChosen});

  final ({String workspaceId, String intentId}) payment;

  /// Which of the two is asked for.
  final AdjustmentWhat of;
  final String? chosen;
  final ValueChanged<String?> onChosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    final read = ref.watch(paymentReportProvider(payment));
    if (read.hasError) {
      return ReadFailureBanner(error: read.error!, onRetry: () => ref.invalidate(paymentReportProvider(payment)));
    }
    if (read.isLoading && !read.hasValue) return const LinearProgressIndicator();
    final refunds = of == AdjustmentWhat.refund;
    final documents = (refunds ? read.settled?.refunds : read.settled?.creditNotes) ?? const <AdjustmentDocument>[];
    if (documents.isEmpty) {
      return Text(refunds ? l10n.payRecordNoRefunds : l10n.payRecordNoCreditNotes, key: const ValueKey('pay-record-none'));
    }
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: AppSpacing.lg),
      child: AppRadioRows<String?>(
        key: const ValueKey('pay-record-documents'),
        selected: chosen,
        onSelected: onChosen,
        rows: [
          for (final d in documents)
            AppRadioRow(
              value: d.id,
              key: ValueKey('pay-record-document-${d.id}'),
              title: Text(d.number),
              subtitle: Text('${format.date(d.day)} · ${format.money(d.cents.abs(), currency: d.currency)}'),
            ),
        ],
      ),
    );
  }
}

/// The sentence under a choice that was missing when the person saved; it goes once the choice is made.
class _FieldError extends StatelessWidget {
  const _FieldError(this.field, this.gaps);

  final String field;

  /// What is missing now, by field.
  final FieldErrors gaps;

  @override
  Widget build(BuildContext context) {
    final shown = FormErrorsScope.maybeOf(context)?.errors.containsKey(field) ?? false;
    final text = shown ? gaps[field] : null;
    if (text == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Text(
        text,
        key: ValueKey('pay-record-missing-$field'),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }
}
