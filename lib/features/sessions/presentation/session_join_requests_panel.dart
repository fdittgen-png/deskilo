// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The requests to join a class waiting for a decision, as staff (and the session's practitioner, where the business
// lets them decide) see them at the desk and on a session's people: who asked, for which class, what they wrote and when
// the request lapses, with Accept and Decline (a decline may give a reason the person reads). And a session's own way to
// join, set by whoever manages the services. The server decides who may decide and judges the acceptance again (a full
// class, the person's pass); its refusal is said in the sessions' refusal words, and an answer that never came is sent
// again with the same request id.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart'
    show myPermissionsProvider;
import '../application/session_join_request_commands.dart';
import '../domain/session_join_requests.dart';
import '../providers/session_booking_providers.dart';
import '../providers/session_join_request_providers.dart';
import '../providers/session_roster_providers.dart';

/// The field key of a decline's reason, under which its problem is reported.
const _reasonKey = 'sessionRequestReason';

/// The waiting requests the caller may decide: of [sessionId], or of every session when null (the desk's list); nothing
/// while none waits.
class SessionJoinRequestsPanel extends ConsumerWidget {
  const SessionJoinRequestsPanel({
    required this.workspaceId,
    this.sessionId,
    super.key,
  });

  final String workspaceId;
  final String? sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(sessionRequestsOnProvider)) return const SizedBox.shrink();
    final key = (workspaceId: workspaceId, sessionId: sessionId);
    return AsyncReadBody<List<JoinRequest>>.part(
      value: ref.watch(waitingJoinRequestsProvider(key)).shownRead(filming: ref.watch(recordingPrivacyProvider)),
      onRetry: () => ref.invalidate(waitingJoinRequestsProvider(key)),
      data: (requests) {
        // the list stands only while a request waits: a class booked directly shows nothing more
        if (requests.isEmpty) return const SizedBox.shrink();
        final l10n = context.l10n;
        return Card.outlined(
          key: ValueKey('session-requests-${sessionId ?? 'all'}'),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.sessionRequestsTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    HelpDot(
                      l10n.sessionRequestsTitle,
                      anchor: HelpAnchor.sessionRequestsDecide,
                    ),
                  ],
                ),
                for (final r in requests)
                  _RequestTile(
                    request: r,
                    workspaceId: workspaceId,
                    namesClass: sessionId == null,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// One waiting request: the person, the class when the list holds several, their message, when it lapses, and the
/// decision for whoever may take it.
class _RequestTile extends ConsumerWidget {
  const _RequestTile({
    required this.request,
    required this.workspaceId,
    required this.namesClass,
  });

  final JoinRequest request;
  final String workspaceId;

  /// The list holds requests of several classes: each names its class and time.
  final bool namesClass;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final r = request;
    final when =
        '${format.dates(DateShape.weekdayDate).format(format.wall(r.startsAt))} · ${format.time(r.startsAt)}';
    final spoken = [r.person, if (namesClass) r.service, when].join(', ');
    Text named(String word) =>
        Text(word, semanticsLabel: l10n.sessionActOn(word, spoken));
    return Padding(
      key: ValueKey('session-request-${r.id}'),
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(r.person, style: Theme.of(context).textTheme.titleSmall),
          if (namesClass) Text('${r.service} · $when'),
          if (r.message case final message? when message.trim().isNotEmpty)
            Text(
              '“${message.trim()}”',
              key: ValueKey('session-request-message-${r.id}'),
            ),
          if (r.lapsesAt case final lapses?)
            Text(
              l10n.sessionRequestLapses(
                '${format.shortDate(lapses)}, ${format.time(lapses)}',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (r.mayDecide)
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                FilledButton.tonal(
                  key: ValueKey('session-request-accept-${r.id}'),
                  onPressed: () => _accept(context, ref),
                  child: named(l10n.sessionRequestAccept),
                ),
                TextButton(
                  key: ValueKey('session-request-decline-${r.id}'),
                  onPressed: () => JoinRequestDecisions.decline(
                    context,
                    workspaceId: workspaceId,
                    request: request,
                  ),
                  child: named(l10n.sessionRequestDecline),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// Accepts the request: the person is booked, or put on the waiting list where the business says so.
  Future<void> _accept(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final outcome = await ref
        .read(sessionJoinRequestCommandsProvider)
        .decide(workspaceId, joinRequestId: request.id, accept: true);
    if (!context.mounted) return;
    switch (outcome) {
      case JoinCommandDone(:final answer):
        _refreshDecided(ref, workspaceId);
        AppSnack.success(
          context,
          answer.outcome == JoinRequestOutcome.waiting
              ? l10n.sessionRequestAcceptedWaiting(request.person)
              : l10n.sessionRequestAcceptedBooked(request.person),
        );
      case JoinCommandRefused(:final error):
        _refreshDecided(ref, workspaceId);
        AppSnack.error(
          context,
          knownRefusalText(l10n, error) ?? l10n.sessionBookingFailed,
        );
      case JoinCommandLost():
        AppSnack.error(
          context,
          l10n.sessionBookingLost,
          action: SnackBarAction(
            key: const ValueKey('session-request-accept-again'),
            label: l10n.sessionBookingSendAgain,
            onPressed: () => _accept(context, ref),
          ),
        );
    }
  }
}

/// The decline's [reason] problem under its field: longer than the server keeps; empty when it may be sent.
FieldErrors _declineReasonProblems(AppLocalizations l10n, String reason) =>
    joinTextTooLong(reason, declineReasonMax)
    ? {_reasonKey: l10n.refusalSessionRequestReasonLong(declineReasonMax)}
    : const {};

/// A session's own way to join, for whoever manages the services: as its service sets it, by booking a place, or on
/// request. Saved the moment it is chosen; a way this app does not know is shown as such and kept.
class SessionJoinModeControl extends ConsumerWidget {
  const SessionJoinModeControl({
    required this.workspaceId,
    required this.sessionId,
    super.key,
  });

  final String workspaceId;
  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(sessionRequestsOnProvider) ||
        !ref
            .watch(myPermissionsProvider)
            .contains(WorkspacePermission.manageServices)) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final key = (workspaceId: workspaceId, sessionId: sessionId);
    final business = ref
        .watch(sessionJoinSettingsProvider(workspaceId))
        .business;
    return AsyncReadBody<SessionJoinChoice>.part(
      value: ref.watch(sessionJoinChoiceProvider(key)),
      onRetry: () => ref.invalidate(sessionJoinChoiceProvider(key)),
      data: (choice) {
        final own = choice.own;
        return AppDropdownField<SessionJoinMode?>(
          // a saved choice is the field's new start
          key: ValueKey('session-join-mode-${own?.wire ?? 'follows'}'),
          value: own,
          label: l10n.sessionJoinModeSession,
          help: HelpDot(
            l10n.sessionJoinModeSession,
            anchor: HelpAnchor.sessionRequestsDecide,
          ),
          items: [
            (
              null,
              l10n.sessionJoinModeFollows(
                _joinModeWords(l10n, choice.service ?? business),
              ),
            ),
            (SessionJoinMode.direct, l10n.settingChoiceSessionsJoinModeDirect),
            (
              SessionJoinMode.request,
              l10n.settingChoiceSessionsJoinModeRequest,
            ),
            if (own == SessionJoinMode.unknown)
              (SessionJoinMode.unknown, l10n.servicesOfferedUnknown),
          ],
          onChanged: own == SessionJoinMode.unknown
              ? null
              : (mode) => _save(context, ref, mode),
        );
      },
    );
  }

  Future<void> _save(
    BuildContext context,
    WidgetRef ref,
    SessionJoinMode? mode,
  ) async {
    final l10n = context.l10n;
    try {
      final now = await ref
          .read(sessionJoinRequestPortProvider)
          .setJoinMode(workspaceId, sessionId, mode);
      ref
        ..invalidate(
          sessionJoinChoiceProvider((
            workspaceId: workspaceId,
            sessionId: sessionId,
          )),
        )
        ..invalidate(upcomingSessionsProvider(workspaceId));
      if (context.mounted) {
        AppSnack.success(
          context,
          l10n.sessionJoinModeSaved(_joinModeWords(l10n, now)),
        );
      }
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'sessions',
        "a session's way to join was not saved",
        error: e,
        stackTrace: st,
      );
      ref.invalidate(
        sessionJoinChoiceProvider((
          workspaceId: workspaceId,
          sessionId: sessionId,
        )),
      );
      if (context.mounted) {
        AppSnack.error(
          context,
          knownRefusalText(l10n, e) ?? l10n.sessionBookingFailed,
        );
      }
    }
  }
}

/// A way to join in the words of the settings' choices.
String _joinModeWords(AppLocalizations l10n, SessionJoinMode mode) =>
    switch (mode) {
      SessionJoinMode.direct => l10n.settingChoiceSessionsJoinModeDirect,
      SessionJoinMode.request => l10n.settingChoiceSessionsJoinModeRequest,
      SessionJoinMode.unknown => l10n.servicesOfferedUnknown,
    };

/// The studio's answers to a request that open over a page: the decline and its reason.
@visibleForTesting
abstract final class JoinRequestDecisions {
  /// Opens the sheet that declines [request], with a reason the person reads.
  static Future<void> decline(
    BuildContext context, {
    required String workspaceId,
    required JoinRequest request,
  }) async {
    final l10n = context.l10n;
    final reason = TextEditingController();
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: l10n.sessionRequestDeclineTitle(request.person),
        submitLabel: l10n.sessionRequestDeclineSubmit,
        submitKey: const ValueKey('session-request-decline-submit'),
        onDispose: reason.dispose,
        validate: () => _declineReasonProblems(l10n, reason.text),
        onSubmit: () async {
          final outcome = await ref
              .read(sessionJoinRequestCommandsProvider)
              .decide(
                workspaceId,
                joinRequestId: request.id,
                accept: false,
                reason: reason.text,
              );
          switch (outcome) {
            case JoinCommandDone():
              _refreshDecided(ref, workspaceId);
              if (ref.context.mounted) {
                AppSnack.success(
                  ref.context,
                  l10n.sessionRequestDeclinedDone(request.person),
                );
              }
              return null;
            case JoinCommandRefused(:final error):
              _refreshDecided(ref, workspaceId);
              return knownRefusalText(l10n, error) ?? l10n.sessionBookingFailed;
            case JoinCommandLost():
              // the same decision keeps its request id: submitting again asks for the first answer
              return l10n.sessionBookingLost;
          }
        },
        builder: (context, refresh) => [
          AppTextField(
            key: const ValueKey('session-request-reason'),
            controller: reason,
            fieldKey: _reasonKey,
            label: l10n.reservationDeleteReasonLabel,
            helper: l10n.sessionRequestDeclineReasonHelp,
            maxLines: 4,
            minLines: 2,
            // no cut-off while typing: a reason past the server's bound is said under the field, as the server says it
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
          ),
        ],
      ),
    );
  }
}

/// Reads again what a decision in [workspaceId] changed: the requests, the people of the sessions and the classes'
/// places.
void _refreshDecided(WidgetRef ref, String workspaceId) => ref
  ..invalidate(waitingJoinRequestsProvider)
  ..invalidate(sessionRosterProvider)
  ..invalidate(rosterDayProvider)
  ..invalidate(upcomingSessionsProvider(workspaceId));
