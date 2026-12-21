// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3639 (studio S10) -- the notices a person gets about the sessions they book, from Classes: being told a booking is
// confirmed, and a reminder before the start, each a switch saved at once. A place held for them and a class called off
// are always told. Whoever teaches also finds a switch for each thing told about their own sessions, as the server
// offers them, and a person whose business sells passes one for the end of a pass. Shown only while the business sends
// session notices.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart'
    show currentWorkspaceProvider, enabledFeaturesSyncProvider;
import '../providers/session_notice_providers.dart';

/// The way to the choices from Classes.
class SessionNoticesButton extends ConsumerWidget {
  const SessionNoticesButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final features = ref.watch(enabledFeaturesSyncProvider);
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    if (workspaceId == null ||
        !features.contains(WorkspaceFeature.sessionNotices)) {
      return const SizedBox.shrink();
    }
    return IconButton(
      key: const ValueKey('session-notices-open'),
      tooltip: context.l10n.sessionNoticesTitle,
      icon: const Icon(Icons.notifications_active_outlined),
      onPressed: () => showAppDialog<void>(
        context: context,
        builder: (_) => SessionNoticesDialog(workspaceId: workspaceId),
      ),
    );
  }
}

/// What [kind] is called on its switch.
String _kindLabel(AppLocalizations l10n, SessionNoticeKind kind) =>
    switch (kind) {
      SessionNoticeKind.booked => l10n.sessionNoticeBooked,
      SessionNoticeKind.reminder => l10n.sessionNoticeReminder,
      SessionNoticeKind.bookedLate => l10n.sessionNoticeBookedLate,
      SessionNoticeKind.cancelledLate => l10n.sessionNoticeCancelledLate,
      SessionNoticeKind.belowMinimum => l10n.sessionNoticeBelowMinimum,
      SessionNoticeKind.passEnding => l10n.sessionNoticePassEnding,
      SessionNoticeKind.unknown => '',
    };

@visibleForTesting
class SessionNoticesDialog extends ConsumerStatefulWidget {
  const SessionNoticesDialog({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  ConsumerState<SessionNoticesDialog> createState() =>
      _SessionNoticesDialogState();
}

class _SessionNoticesDialogState extends ConsumerState<SessionNoticesDialog> {
  /// The kind whose save is in flight: its switch waits for the answer.
  SessionNoticeKind? _saving;

  Future<void> _choose(SessionNoticeKind kind, bool enabled) async {
    setState(() => _saving = kind);
    try {
      await ref
          .read(sessionNoticeChoicesPortProvider)
          .choose(widget.workspaceId, kind, enabled: enabled);
      ref.invalidate(sessionNoticeChoicesProvider(widget.workspaceId));
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'sessions',
        'a session notice choice was not saved',
        error: e,
        stackTrace: st,
      );
      if (mounted) {
        AppSnack.error(context, context.l10n.sessionNoticesSaveFailed);
      }
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final choices = ref.watch(sessionNoticeChoicesProvider(widget.workspaceId));
    return AlertDialog(
      title: Row(
        children: [
          Expanded(child: Text(l10n.sessionNoticesTitle)),
          HelpDot(l10n.sessionNoticesTitle, anchor: HelpAnchor.sessionNotices),
        ],
      ),
      content: SingleChildScrollView(
        child: AsyncReadBody<List<SessionNoticeChoice>>.part(
          value: choices,
          onRetry: () =>
              ref.invalidate(sessionNoticeChoicesProvider(widget.workspaceId)),
          data: (list) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.sessionNoticesIntro),
              for (final c in list)
                SwitchListTile(
                  key: ValueKey('session-notice-${c.raw}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(_kindLabel(l10n, c.kind)),
                  value: c.enabled,
                  onChanged: _saving == null ? (v) => _choose(c.kind, v) : null,
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('session-notices-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }
}
