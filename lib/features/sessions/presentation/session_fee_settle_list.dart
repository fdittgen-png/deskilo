// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sessions that are not on a fee statement yet, each with what is missing and the way to settle it: naming the
// engagement it was given under, setting a fee, or closing its attendance.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart'
    show myPermissionsProvider;
import '../domain/session_engagement_choice.dart' show SessionEngagementWaiting;
import '../providers/session_fee_providers.dart';
import '../providers/session_providers.dart'
    show sessionEngagementCommandsProvider;
import 'practitioner_engagement_words.dart';
import 'session_fee_rule_sheet.dart';
import 'session_fee_words.dart' show feeWorthGapWords;
import 'session_refused_text.dart';

/// The [sessions] still to settle of a statement in [currency]; [onSettled] runs after one may have been.
class SessionFeeSettleList extends StatelessWidget {
  const SessionFeeSettleList({
    super.key,
    required this.workspaceId,
    required this.supplierId,
    required this.currency,
    required this.sessions,
    required this.onSettled,
  });

  final String workspaceId;

  /// The supplier the statement is of.
  final String supplierId;
  final String currency;
  final List<FeeSessionToSettle> sessions;
  final Future<void> Function() onSettled;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('fee-settle'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.sessionFeeSettleTitle, style: theme.textTheme.titleMedium),
        Text(l10n.sessionFeeSettleHint, style: theme.textTheme.bodySmall),
        for (final s in sessions)
          _ToSettle(
            // a session two teachers gave is to settle once for each
            key: ValueKey('fee-settle-${s.sessionId}-${s.practitionerId}'),
            workspaceId: workspaceId,
            supplierId: supplierId,
            currency: currency,
            session: s,
            onSettled: onSettled,
          ),
      ],
    );
  }
}

/// One session to settle.
class _ToSettle extends ConsumerWidget {
  const _ToSettle({
    super.key,
    required this.workspaceId,
    required this.supplierId,
    required this.currency,
    required this.session,
    required this.onSettled,
  });

  final String workspaceId;

  /// The supplier the statement is of.
  final String supplierId;
  final String currency;
  final FeeSessionToSettle session;
  final Future<void> Function() onSettled;

  /// Names [engagementId] as what the session was given under.
  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    String engagementId,
  ) async {
    final l10n = context.l10n;
    final refused = await ref
        .read(sessionEngagementCommandsProvider)
        .choose(
          workspaceId,
          SessionEngagementWaiting(
            sessionId: session.sessionId,
            revision: session.revision,
            startsAt: session.startsAt,
            serviceName: session.serviceName,
            practitionerName: session.practitionerName,
          ),
          engagementId,
        );
    if (refused != null && context.mounted) {
      AppSnack.error(
        context,
        sessionResourceRefusalText(l10n, refused, nameTaken: ''),
      );
    }
    // read again either way: a choice made from an older read shows the session as it is now
    await onSettled();
  }

  /// Sets a fee for the engagement of the session, from the session's day on.
  Future<void> _setFee(BuildContext context, String engagementId) async {
    final saved = await showSessionFeeRuleSheet(
      context,
      FeeRuleTarget(
        workspaceId: workspaceId,
        supplierId: supplierId,
        engagementId: engagementId,
        practitionerId: session.practitionerId,
        currency: currency,
        from: session.day,
        services: [
          if (session.serviceId case final id?) (id, session.serviceName),
        ],
      ),
    );
    if (saved) await onSettled();
  }

  /// Opens the page at [address], and reads the statement again on the way back.
  Future<void> _visit(BuildContext context, String address) async {
    await context.push<void>(address);
    await onSettled();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final held = ref.watch(myPermissionsProvider);
    final staff = held.contains(WorkspacePermission.manageServices);
    final engagementId = session.engagementId;
    final (String why, List<Widget> ways) = switch (session.reason) {
      FeeSettleReason.noEngagement when session.choices.isEmpty => (
        l10n.sessionFeeSettleNoChoice,
        [
          if (staff)
            _way(
              'teachers',
              l10n.sessionFeeOpenTeachers,
              () => _visit(context, Routes.sessionPractitioners),
            ),
        ],
      ),
      FeeSettleReason.noEngagement => (
        l10n.sessionFeeSettleEngagement,
        [
          if (staff)
            for (final c in session.choices)
              _way(
                'as-${c.id}',
                l10n.sessionFeeSettleGivenAs(engagementKindWord(l10n, c.kind)),
                () => _choose(context, ref, c.id),
              ),
        ],
      ),
      FeeSettleReason.noRule => (
        l10n.sessionFeeSettleRule,
        [
          if (engagementId != null)
            _way(
              'rule',
              l10n.sessionFeeSet,
              () => _setFee(context, engagementId),
            ),
        ],
      ),
      // who has still to pay stands on the roster of the class, as an open attendance does
      FeeSettleReason.notClosed || FeeSettleReason.worthOpen => (
        session.reason == FeeSettleReason.notClosed
            ? l10n.sessionFeeSettleAttendance
            : l10n.sessionFeeSettleWorth(feeWorthGapWords(l10n, session.worthMissing)),
        [
          if (held.contains(WorkspacePermission.viewRoster))
            _way(
              'roster',
              l10n.sessionFeeOpenRoster,
              () => _visit(context, Routes.sessionRosterOf(session.sessionId)),
            ),
        ],
      ),
      FeeSettleReason.other => (l10n.sessionFeeSettleOther, const <Widget>[]),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        Text(
          [
            format.calendarDay(session.day),
            session.serviceName,
            session.practitionerName,
          ].join(' · '),
        ),
        Text(why, style: Theme.of(context).textTheme.bodySmall),
        if (ways.isEmpty && session.reason != FeeSettleReason.other)
          Text(
            l10n.sessionFeeSettleStaff,
            style: Theme.of(context).textTheme.bodySmall,
          )
        else
          Wrap(spacing: 8, runSpacing: 4, children: ways),
      ],
    );
  }

  /// A button that settles the session.
  Widget _way(String id, String label, VoidCallback onPressed) =>
      OutlinedButton(
        key: ValueKey('fee-settle-${session.sessionId}-$id'),
        onPressed: onPressed,
        child: Text(label),
      );
}
