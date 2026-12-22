// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does with a class joined on request: asks to join it, with an optional message as long as the business
// allows, then sees it waiting for the studio and may withdraw it. The server judges every rule (requests closed, one
// already waiting, a place already held); its refusal is said in the sessions' refusal words. An answer that never came
// is asked for again with the same request id, so nothing is sent twice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../application/session_join_request_commands.dart';
import '../domain/session_booking.dart';
import '../domain/session_join_requests.dart';
import '../providers/session_booking_providers.dart';
import '../providers/session_join_request_providers.dart';

/// The field key of a request's message, under which its problem is reported.
const _messageKey = 'sessionRequestMessage';

/// Where the person's latest request for a class stands, in their words: waiting for the studio, or not accepted (with
/// the reason when one was given); null when there is none to say.
String? joinRequestText(AppLocalizations l10n, JoinRequest? request) =>
    switch (request?.state) {
      JoinRequestState.requested => l10n.sessionRequestWaiting,
      JoinRequestState.declined => switch (request?.reason?.trim()) {
        final String reason when reason.isNotEmpty =>
          l10n.eventSessionRequestDeclinedReason(reason),
        _ => l10n.eventSessionRequestDeclined,
      },
      _ => null,
    };

/// The person's latest request for [session] (or for its course) among [requests]; null when they sent none.
JoinRequest? latestJoinRequest(
  List<JoinRequest> requests,
  BookableSession session,
) {
  JoinRequest? latest;
  for (final r in requests) {
    if (!r.concerns(session.id, session.courseSeriesId)) continue;
    final at = r.sentAt;
    if (latest == null ||
        (at != null && latest.sentAt != null && at.isAfter(latest.sentAt!))) {
      latest = r;
    }
  }
  return latest;
}

/// What the person does with a request to join that opens over a page: asking, and withdrawing.
abstract final class JoinRequestActs {
  /// Opens the sheet that sends [memberId]'s request for [session]. The message field
  /// is offered only when the business lets a request carry one.
  static Future<void> ask(
    BuildContext context, {
    required String workspaceId,
    required String memberId,
    required BookableSession session,
  }) async {
    final l10n = context.l10n;
    final message = TextEditingController();
    await showScopedFormSheet(context, (ref) {
      final max = ref.read(sessionJoinSettingsProvider(workspaceId)).messageMax;
      return AppFormSheet(
        title: l10n.sessionRequestSheetTitle(session.serviceName),
        submitLabel: l10n.sessionRequestSend,
        submitKey: const ValueKey('session-request-send'),
        onDispose: message.dispose,
        validate: () => joinTextTooLong(message.text, max)
            ? {_messageKey: l10n.refusalSessionRequestMessageLong(max)}
            : const {},
        onSubmit: () async {
          final outcome = await ref
              .read(sessionJoinRequestCommandsProvider)
              .send(
                workspaceId,
                sessionId: session.id,
                courseSeriesId: session.courseSeriesId,
                memberId: memberId,
                message: max > 0 ? message.text : '',
              );
          switch (outcome) {
            case JoinCommandDone():
              _refreshMine(ref, workspaceId, memberId);
              if (ref.context.mounted) {
                AppSnack.success(ref.context, l10n.sessionRequestSent);
              }
              return null;
            case JoinCommandRefused(:final error):
              return knownRefusalText(l10n, error) ?? l10n.sessionBookingFailed;
            case JoinCommandLost():
              // the same request keeps its id: sending again asks for the first answer
              return l10n.sessionBookingLost;
          }
        },
        builder: (context, refresh) => [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.sessionRequestSheetBody,
                  key: const ValueKey('session-request-body'),
                ),
              ),
              HelpDot(
                l10n.sessionRequestsTitle,
                anchor: HelpAnchor.sessionRequests,
              ),
            ],
          ),
          if (max > 0) ...[
            const FormGap(),
            AppTextField(
              key: const ValueKey('session-request-message'),
              controller: message,
              fieldKey: _messageKey,
              label: l10n.sessionRequestMessage,
              helper: l10n.sessionRequestMessageHelp(max),
              maxLines: 4,
              minLines: 2,
              maxLength: max,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
            ),
          ],
        ],
      );
    });
  }

  /// Asks first, then withdraws [request] of [memberId]; [spoken] names the class in the question.
  static Future<void> withdraw(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required String memberId,
    required JoinRequest request,
    required String spoken,
  }) async {
    final l10n = context.l10n;
    final go = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l10n.sessionRequestWithdrawTitle),
        content: Text(l10n.sessionRequestWithdrawBody(spoken)),
        actions: [
          TextButton(
            key: const ValueKey('session-request-keep'),
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l10n.sessionRequestKeep),
          ),
          FilledButton(
            key: const ValueKey('session-request-withdraw-confirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l10n.sessionRequestWithdraw),
          ),
        ],
      ),
    );
    if (go != true || !context.mounted) return;
    Future<void> send() async {
      final outcome = await ref
          .read(sessionJoinRequestCommandsProvider)
          .withdraw(workspaceId, joinRequestId: request.id);
      if (!context.mounted) return;
      switch (outcome) {
        case JoinCommandDone():
          _refreshMine(ref, workspaceId, memberId);
          AppSnack.success(context, l10n.sessionRequestWithdrawn);
        case JoinCommandRefused(:final error):
          _refreshMine(ref, workspaceId, memberId);
          AppSnack.error(
            context,
            knownRefusalText(l10n, error) ?? l10n.sessionBookingFailed,
          );
        case JoinCommandLost():
          AppSnack.error(
            context,
            l10n.sessionBookingLost,
            action: SnackBarAction(
              key: const ValueKey('session-request-send-again'),
              label: l10n.sessionBookingSendAgain,
              onPressed: send,
            ),
          );
      }
    }

    await send();
  }
}

/// Reads again what the person's requests and places changed: their requests, the classes and their bookings.
void _refreshMine(WidgetRef ref, String workspaceId, String memberId) => ref
  ..invalidate(myJoinRequestsProvider(workspaceId))
  ..invalidate(upcomingSessionsProvider(workspaceId))
  ..invalidate(
    memberSessionBookingsProvider((
      workspaceId: workspaceId,
      memberId: memberId,
    )),
  );
