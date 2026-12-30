// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form in which a person says what one refund, dispute or fee of a payment provider was.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/codes/dk_code.dart';
import '../../../../core/data/server_error.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/payment_reversals.dart';
import '../../domain/payment_adjustment.dart';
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
  final form = _Answer(record, workspaceId);
  final saved = await showScopedFormSheet(context, (ref) => form.sheet(context, ref, payment));
  return saved ? form.said : null;
}

/// What is typed and chosen while the form is open.
class _Answer {
  _Answer(this.record, this.workspaceId)
    // a fee is proposed as one; everything else starts without a choice
    : what = record.kind == AdjustmentKind.fee ? AdjustmentWhat.fee : null;

  final String workspaceId;

  /// The record as it was last read: the provider may change it while the form is open.
  PaymentAdjustment record;
  AdjustmentWhat? what;
  String? creditNoteId;
  String? refundId;
  OwesAgain? owes;
  final _fields = FormControllers(const {'sentence': ''});

  /// What was saved.
  AdjustmentStatement? said;

  /// The answer as it stands in the form.
  AdjustmentStatement get _statement => AdjustmentStatement(
    what: what,
    creditNoteId: creditNoteId,
    refundId: refundId,
    sentence: _fields['sentence'].text,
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

  /// Saves; a refusal answers its sentence and leaves the form as it is.
  Future<String?> _save(WidgetRef ref, AppLocalizations l10n, String intentId) async {
    final statement = _statement;
    try {
      await sayWhatRecordWas(ref, record, statement);
      said = statement;
      return null;
    } on Object catch (e, st) {
      TraceLogger.instance.log(TraceLevel.warn, 'money', 'the answer about a payment was refused', error: e, stackTrace: st);
      if (serverErrorCode(e) != DkCode.dkw02) return l10n.payRecordRefused;
      final provider = paymentReportProvider((workspaceId: workspaceId, intentId: intentId));
      ref.invalidate(provider);
      final now = await ref.read(provider.future);
      record = now?.records.where((r) => r.id == record.id).firstOrNull ?? record;
      return l10n.payRecordChanged(recordStateWord(l10n, record));
    }
  }

  /// The form over [payment].
  AppFormSheet sheet(BuildContext context, WidgetRef ref, ReportedPayment payment) {
    final l10n = context.l10n;
    final format = ref.read(appFormatProvider);
    final payments = (workspaceId: workspaceId, intentId: payment.id);
    return AppFormSheet(
      title: l10n.payRecordFormTitle,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('pay-record-save'),
      onDispose: _fields.dispose,
      validate: () => _errors(l10n),
      onSubmit: () => _save(ref, l10n, payment.id),
      builder: (context, refresh) {
        final gaps = _errors(l10n);
        void set(VoidCallback change) {
          change();
          refresh();
        }

        return [
          Text(
            [recordKindWord(l10n, record.kind), recordAmountWord(l10n, format, record), recordStateWord(l10n, record)].join(' · '),
            key: const ValueKey('pay-record-now'),
          ),
          const FormGap(),
          AppRadioRows<AdjustmentWhat?>(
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
              controller: _fields['sentence'],
              key: const ValueKey('pay-record-sentence'),
              fieldKey: 'sentence',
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
      },
    );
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
      padding: const EdgeInsetsDirectional.only(start: 24),
      child: AppRadioRows<String?>(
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
