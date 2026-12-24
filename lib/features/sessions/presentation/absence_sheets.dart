// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheets of an absence: ask, report, more days, back, withdraw. Each keeps what was typed while it is open, says a
// refusal in place, and sends one request id for one intent, however often it is tried.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/sent_requests.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/calendar_days.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../providers/member_absence_providers.dart';
import 'absence_words.dart';
import 'roster_refusal_text.dart';

/// One command sent to the server under a request id.
typedef _Send = Future<MemberAbsence> Function(MemberAbsencePort port, String requestId);

/// Sends [send] under the id of [intent] for [key] and answers what the sheet says: null once it is done.
Future<String?> _submit(WidgetRef ref, SameIntent intent, String key, {required String done, required _Send send}) async {
  final l10n = ref.context.l10n;
  final id = intent.idFor(key);
  try {
    await sentRequests.send(id, () => send(ref.read(memberAbsencePortProvider), id));
  } on Object catch (e, st) {
    // a lost answer keeps the request id: sending again asks for the first answer
    if (isTransientNetworkFailure(e)) return l10n.absenceLost;
    TraceLogger.instance.warn('sessions', 'a change of an absence was refused', error: e, stackTrace: st);
    return knownRefusalText(l10n, e) ?? sessionNotDoneText(l10n, e);
  }
  if (!ref.context.mounted) return null;
  readAbsencesAgain(ref);
  AppSnack.success(ref.context, done);
  return null;
}

/// Somebody else an absence is about: whoever manages the members acts for them, and the sheet names them.
typedef AbsentPerson = ({String memberId, String name});

/// The choice of the reason, with who reads it.
class _KindChoice extends StatelessWidget {
  const _KindChoice({super.key, required this.value, required this.onChanged});

  final AbsenceKind? value;
  final ValueChanged<AbsenceKind> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.absenceKindLabel, style: Theme.of(context).textTheme.labelLarge),
        Text(l10n.absenceKindHelper, style: Theme.of(context).textTheme.bodySmall),
        const FormGap(),
        AppChoiceChips<AbsenceKind>(
          key: const ValueKey('absence-kinds'),
          choices: [
            for (final kind in AbsenceKind.values)
              AppChoice(value: kind, key: ValueKey('absence-kind-${kind.wire}'), label: absenceKindWords(l10n, kind)),
          ],
          selected: value,
          onSelected: onChanged,
        ),
      ],
    );
  }
}

/// Asks [business] for days away, or for the morning or the afternoon of one, for the reader or for [person]. True once it was sent.
Future<bool> showAbsenceAskSheet(
  BuildContext context, {
  required String workspaceId,
  required String business,
  required DateTime today,
  AbsentPerson? person,
}) {
  final l10n = context.l10n;
  final intent = SameIntent();
  AbsenceKind? kind;
  DateTime? first = addCalendarDays(today, 1);
  DateTime? last = first;
  var part = AbsencePart.day;
  // only one day has halves
  bool oneDay() => first != null && last != null && absenceDay(first!) == absenceDay(last!);
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: person == null ? l10n.absenceAsk : l10n.employmentAbsenceAskFor(person.name),
      submitLabel: l10n.absenceSend,
      submitKey: const ValueKey('absence-ask-send'),
      onSubmit: () async {
        if (kind == null) return l10n.absenceKindMissing;
        if (first == null || last == null || last!.isBefore(first!)) return l10n.absenceDayMissing;
        final wish = AbsenceWish(kind: kind!, first: first!, last: last!, part: oneDay() ? part : AbsencePart.day, memberId: person?.memberId);
        return _submit(
          ref,
          intent,
          wish.key,
          done: l10n.absenceAsked,
          send: (port, id) => port.request(workspaceId, requestId: id, wish: wish),
        );
      },
      builder: (context, refresh) => [
        Text(person == null ? l10n.absenceAskLead(business) : l10n.employmentAbsenceSeen(person.name), key: const ValueKey('absence-ask-lead')),
        const FormGap(),
        AppDateField(
          key: const ValueKey('absence-first'),
          label: l10n.bookPeriodsFrom,
          value: first,
          first: today,
          isRequired: true,
          onChanged: (read) {
            final day = read.date;
            // a last day left behind the first follows it
            if (day != null && (last == null || last!.isBefore(day) || oneDay())) last = day;
            first = day;
            refresh();
          },
        ),
        const FormGap(),
        AppDateField(
          key: const ValueKey('absence-last'),
          label: l10n.bookPeriodsTo,
          value: last,
          first: today,
          isRequired: true,
          onChanged: (read) {
            last = read.date;
            refresh();
          },
        ),
        if (oneDay()) ...[
          const FormGap(),
          AppChoiceChips<AbsencePart>(
            key: const ValueKey('absence-parts'),
            choices: [
              for (final p in AbsencePart.values)
                AppChoice(value: p, key: ValueKey('absence-part-${p.wire}'), label: absencePartWords(l10n, p)),
            ],
            selected: part,
            onSelected: (p) {
              part = p;
              refresh();
            },
          ),
        ],
        const FormGap(),
        _KindChoice(
          key: const ValueKey('absence-ask-kind'),
          value: kind,
          onChanged: (k) {
            kind = k;
            refresh();
          },
        ),
      ],
    ),
  );
}

/// Reports to [business] that the reader, or [person], is away from now on. True once it was sent.
Future<bool> showAbsenceReportSheet(
  BuildContext context, {
  required String workspaceId,
  required String business,
  AbsentPerson? person,
}) {
  final l10n = context.l10n;
  final intent = SameIntent();
  AbsenceKind? kind;
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: person == null ? l10n.absenceReport : l10n.employmentAbsenceReportFor(person.name),
      submitLabel: l10n.absenceReportSend,
      submitKey: const ValueKey('absence-report-send'),
      onSubmit: () async {
        final chosen = kind;
        if (chosen == null) return l10n.absenceKindMissing;
        // one report for one sheet, whatever reason it carries: a lost answer never leaves two absences without an end
        return _submit(
          ref,
          intent,
          'report',
          done: person == null ? l10n.absenceReported : l10n.employmentAbsenceReported(person.name),
          send: (port, id) => port.report(workspaceId, requestId: id, kind: chosen, memberId: person?.memberId),
        );
      },
      builder: (context, refresh) => [
        Text(person == null ? l10n.absenceReportLead(business) : l10n.employmentAbsenceSeen(person.name), key: const ValueKey('absence-report-lead')),
        const FormGap(),
        _KindChoice(
          key: const ValueKey('absence-report-kind'),
          value: kind,
          onChanged: (k) {
            kind = k;
            refresh();
          },
        ),
      ],
    ),
  );
}

/// Asks for more days of [absence], the reader's own or that of [person]; where it has no end, moves the day of the next look. True once it was sent.
Future<bool> showAbsenceExtendSheet(
  BuildContext context, {
  required String workspaceId,
  required MemberAbsence absence,
  required DateTime today,
  AbsentPerson? person,
}) {
  final l10n = context.l10n;
  final intent = SameIntent();
  final from = addCalendarDays(absence.lastDay ?? today, 1);
  DateTime? until = from;
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: person == null ? l10n.absenceExtend : l10n.employmentAbsenceExtendFor(person.name),
      submitLabel: l10n.absenceSend,
      submitKey: const ValueKey('absence-extend-send'),
      onSubmit: () async {
        final day = until;
        if (day == null) return l10n.absenceDayMissing;
        return _submit(
          ref,
          intent,
          absenceDay(day),
          done: l10n.absenceExtended,
          send: (port, id) => port.extend(workspaceId, requestId: id, absenceId: absence.id, until: day),
        );
      },
      builder: (context, refresh) => [
        Text(
          absence.endsAt != null
              ? l10n.absenceExtendLead
              : person == null
              ? l10n.absenceExtendOpenLead
              : l10n.employmentAbsenceExtendOpenLead,
          key: const ValueKey('absence-extend-lead'),
        ),
        const FormGap(),
        AppDateField(
          key: const ValueKey('absence-until'),
          label: l10n.absenceUntilDay,
          value: until,
          first: from,
          isRequired: true,
          onChanged: (read) {
            until = read.date;
            refresh();
          },
        ),
      ],
    ),
  );
}

/// Ends [absence]: the reader, or [person], is back. True once it was sent.
Future<bool> showAbsenceBackSheet(
  BuildContext context, {
  required String workspaceId,
  required MemberAbsence absence,
  AbsentPerson? person,
}) {
  final l10n = context.l10n;
  final intent = SameIntent();
  return showScopedFormSheet(
    context,
    (ref) => _confirmSheet(
      title: person == null ? l10n.absenceBack : l10n.employmentAbsenceBackFor(person.name),
      lead: person == null ? l10n.absenceBackLead : l10n.employmentAbsenceBackLead,
      name: 'back',
      onSubmit: () => _submit(
        ref,
        intent,
        'back',
        done: person == null ? l10n.absenceBackDone : l10n.employmentAbsenceBackDone(person.name),
        send: (port, id) => port.comeBack(workspaceId, requestId: id, absenceId: absence.id),
      ),
    ),
  );
}

/// Takes [absence], the reader's own or that of [person], back before it begins. True once it was sent.
Future<bool> showAbsenceWithdrawSheet(
  BuildContext context, {
  required String workspaceId,
  required MemberAbsence absence,
  AbsentPerson? person,
}) {
  final l10n = context.l10n;
  final intent = SameIntent();
  return showScopedFormSheet(
    context,
    (ref) => _confirmSheet(
      title: person == null ? l10n.absenceWithdraw : l10n.employmentAbsenceWithdrawFor(person.name),
      lead: person == null ? l10n.absenceWithdrawLead : l10n.employmentAbsenceWithdrawLead,
      name: 'withdraw',
      onSubmit: () => _submit(
        ref,
        intent,
        'withdraw',
        done: l10n.absenceWithdrawn,
        send: (port, id) => port.withdraw(workspaceId, requestId: id, absenceId: absence.id),
      ),
    ),
  );
}

/// A sheet that says what happens and does it with its one button.
AppFormSheet _confirmSheet({
  required String title,
  required String lead,
  required String name,
  required Future<String?> Function() onSubmit,
}) => AppFormSheet(
  title: title,
  submitLabel: title,
  submitKey: ValueKey('absence-$name-send'),
  onSubmit: onSubmit,
  builder: (context, refresh) => [Text(lead, key: ValueKey('absence-$name-lead'))],
);
