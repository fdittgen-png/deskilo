// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The request for more half days in one month. While the answer to a sent request is not known the number rests and the
// button sends the same request, which the server files once. What the person asked for in that month and still waits
// for a decision is said before anything more is sent.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../events/providers/asked_half_days_provider.dart';
import '../providers/outstanding_attempts.dart';
import '../providers/outstanding_requests.dart';
import 'invoicing/credit_note_held.dart';
import 'unanswered_request_text.dart';

/// The most half days one request may ask for, as the server takes them.
const _halfDaysMax = 100;

/// The form for more half days in [period]: what was typed, and the request whose answer did not come.
class QuotaRequestForm {
  QuotaRequestForm._(
    BuildContext context,
    WidgetRef ref, {
    required this.workspaceId,
    required this.period,
  }) : l10n = context.l10n,
       _outstanding = ref.read(outstandingQuotaRequestsProvider) {
    _sent = _outstanding[_key];
    _unknown = _sent != null;
    _fields = FormControllers({_countField: '${_sent?.halfDays ?? ''}'});
  }

  /// Asks for more half days in [period] ('YYYY-MM'): they count once whoever decides accepts them.
  static Future<void> open(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required String period,
  }) => showScopedFormSheet(
    context,
    QuotaRequestForm._(
      context,
      ref,
      workspaceId: workspaceId,
      period: period,
    ).form,
  );

  static const _countField = 'count';

  final String workspaceId, period;
  final AppLocalizations l10n;

  /// The requests whose answer is outstanding, this one among them from the moment it is sent until it is answered.
  final OutstandingAttempts<QuotaAttempt> _outstanding;

  late final FormControllers _fields;

  /// The scope of the open form, for its reads and its messages.
  late WidgetRef _form;

  /// What was sent: the same number goes under the same id again, another number is another request.
  QuotaAttempt? _sent;

  /// Whether the answer to [_sent] is not known, and whether the server is being asked.
  bool _unknown = false, _asking = false;

  String get _key => '$workspaceId|$period';

  int? get _count => switch (int.tryParse(_fields[_countField].text.trim())) {
    final count? when count >= 1 && count <= _halfDaysMax => count,
    _ => null,
  };

  /// The form itself, in the scope it is opened with.
  AppFormSheet form(WidgetRef ref) {
    _form = ref;
    return AppFormSheet(
      title: l10n.quotaRequestTitle,
      submitLabel: l10n.moneySubmitPayment,
      submitKey: const ValueKey('money-submit-payment-2'),
      onDispose: _fields.dispose,
      validate: () => {
        if (!_unknown && _count == null)
          _countField: l10n.scheduleEveryProblem(_halfDaysMax),
      },
      onSubmit: _submit,
      builder: (context, refresh) => [
        CreditNoteHeld(
          held: _asking,
          staysOpen: true,
          child: CreditNoteHeld(
            held: _unknown,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _entries(context),
            ),
          ),
        ),
      ],
    );
  }

  /// Sends the request. Null closes the form; a sentence is shown in it and it stays open. That the answer is missing is
  /// said above the number, also when the form is opened again.
  Future<String?> _submit() async {
    if (!_outstanding.isSignedIn(_form)) return l10n.payBackAccountUnconfirmed;
    final attempt = _sent = _taken();
    _asking = true;
    _outstanding[_key] = attempt;
    try {
      _unknown = false;
      final problem = await guardSave(
        domain: 'money',
        message: 'quota request failed',
        requestId: attempt.requestId,
        action: () => _form
            .read(eventRepositoryProvider)
            .requestQuotaExtension(
              workspaceId,
              requestId: attempt.requestId,
              period: period,
              halfDays: attempt.halfDays,
            ),
        problem: (error) {
          _unknown = requestMayStand(error);
          return requestFailureText(l10n, error);
        },
      );
      if (!_unknown) _outstanding.remove(_key);
      final context = _form.context;
      if (!context.mounted) return problem;
      // Also without an answer: the list then shows whether the request arrived.
      _form.invalidate(eventsProvider);
      if (problem == null) AppSnack.success(context, l10n.quotaRequestPending);
      return _unknown ? '' : problem;
    } finally {
      _asking = false;
    }
  }

  /// The request made of the number as it stands: the same number keeps its id until it is answered.
  QuotaAttempt _taken() {
    final sent = _sent;
    if (sent != null && (_unknown || sent.halfDays == _count)) return sent;
    return (requestId: newRequestId(), halfDays: _count!);
  }

  List<Widget> _entries(BuildContext context) => [
    Text(
      l10n.quotaRequestExplainer(period),
      style: Theme.of(context).textTheme.bodySmall,
    ),
    _waiting(),
    if (_unknown) ...[
      const FormGap(),
      Semantics(
        liveRegion: true,
        child: Text(
          l10n.requestUnanswered,
          key: const ValueKey('quota-request-unanswered'),
        ),
      ),
    ],
    const FormGap(),
    AppTextField(
      key: const ValueKey('quota-request-count'),
      controller: _fields[_countField],
      fieldKey: _countField,
      label: l10n.quotaRequestCountLabel,
      keyboardType: TextInputType.number,
      autofocus: true,
    ),
  ];

  /// What the person already asked for in this month and nobody decided yet; nothing while there is none.
  Widget _waiting() => Consumer(
    builder: (context, ref, _) {
      final waits = ref.watch(askedHalfDaysProvider(period)).settled ?? 0;
      return waits == 0
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: Text(
                l10n.quotaRequestWaiting(waits),
                key: const ValueKey('quota-request-waiting'),
              ),
            );
    },
  );
}
