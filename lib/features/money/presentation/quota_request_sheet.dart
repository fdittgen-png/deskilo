// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The request for more half days in one month. While the answer to a sent request is not known the number rests and the
// button sends the same request, which the server files once; what became of it meanwhile is said, and only a request
// that no longer stands is followed by a new one. What the person asked for in that month and still waits for a decision
// is said before anything more is sent.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../events/domain/event_repository.dart';
import '../../events/domain/workspace_event.dart';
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

  /// The month the half days are asked for.
  BusinessMonth get _month => (workspaceId: workspaceId, period: period);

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
    final again = _unknown;
    final attempt = _sent = _taken();
    _asking = true;
    _outstanding[_key] = attempt;
    try {
      _unknown = false;
      final events = _form.read(eventRepositoryProvider);
      String? id;
      final problem = await guardSave(
        domain: 'money',
        message: 'quota request failed',
        requestId: attempt.requestId,
        action: () async => id = await events.requestQuotaExtension(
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
      // a request whose answer was missing may have been decided since
      final fate = problem == null && again ? await _fateOf(events, id!) : RequestFate.waits;
      if (fate == RequestFate.gone) _sent = null;
      final context = _form.context;
      if (!context.mounted) return problem;
      // Also without an answer: the lists then show whether the request arrived.
      _form
        ..invalidate(eventsProvider)
        ..invalidate(askedHalfDaysProvider(_month));
      if (problem != null) return _unknown ? '' : problem;
      return sayRequestFate(context, fate, waits: l10n.quotaRequestPending);
    } finally {
      _asking = false;
    }
  }

  /// What became of the request [id], as the server has it now.
  Future<RequestFate> _fateOf(EventRepository events, String id) => guardRead(
    domain: 'money',
    message: 'quota request could not be read again',
    read: () async => switch ((await events.fetchEvent(id))?.status) {
      EventStatus.pending => RequestFate.waits,
      EventStatus.confirmed || EventStatus.applied => RequestFate.approved,
      EventStatus.rejected || EventStatus.expired || EventStatus.withdrawn => RequestFate.gone,
      EventStatus.unknown || null => RequestFate.unread,
    },
    fallback: (_) => RequestFate.unread,
  );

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

  /// What the person already asked for in this month and nobody decided yet; nothing while there is none. While the answer
  /// to a request is missing it may be among them, and what is sent again adds nothing: only else the next one is said to
  /// come on top.
  Widget _waiting() => Consumer(
    builder: (context, ref, _) {
      final read = ref.watch(askedHalfDaysProvider(_month));
      if (read.hasError && !read.hasValue) {
        return ReadFailureBanner(
          error: read.error!,
          onRetry: () => ref.invalidate(askedHalfDaysProvider(_month)),
          retryKey: const ValueKey('quota-request-waiting-retry'),
        );
      }
      final waits = read.settled ?? 0; // empty-ok: still reading, a failure is said above
      return waits == 0
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.quotaRequestWaiting(waits),
                    key: const ValueKey('quota-request-waiting'),
                  ),
                  if (!_unknown)
                    Text(
                      l10n.quotaRequestOnTop,
                      key: const ValueKey('quota-request-on-top'),
                    ),
                ],
              ),
            );
    },
  );
}
