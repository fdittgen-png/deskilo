// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/messaging_windows.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/me_kit/me_peek.dart';
import '../../../workspace/domain/member_note.dart';
import '../../../workspace/domain/member_note_refs.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/message_marks.dart';
import '../../domain/messenger.dart';
import '../../domain/whatsapp_handover.dart';
import '../../providers/messenger_providers.dart';
import '../../providers/whatsapp_handover_providers.dart';
import 'edit_message_dialog.dart';
import 'forward_target_sheet.dart';
import 'message_history_sheet.dart';
import 'refusal_text.dart';
import 'whatsapp_handover_strip.dart';

/// The message an action sheet is about — whichever thread it sits in.
class MessageRef {
  const MessageRef({
    required this.kind,
    required this.messageId,
    required this.contextKind,
    required this.contextId,
    required this.mine,
    this.noForward = false,
    this.source = '',
    this.body = '',
    this.sentAt,
    this.isNotice = false,
    this.starred = false,
    this.myReaction,
  });

  final MessageKind kind;
  final String messageId;
  final MessageContextKind contextKind;
  final String contextId;
  final bool mine;
  final bool noForward;
  final String source;

  /// The words (for copy and edit), when it was sent (the edit window), and
  /// my current marks on it (0382).
  final String body;
  final DateTime? sentAt;
  final bool isNotice;
  final bool starred;
  final String? myReaction;

  /// The author may correct a message for [window] (`messaging.edit_window_minutes`).
  bool editableAt(DateTime now, Duration window) =>
      mine &&
      !isNotice &&
      sentAt != null &&
      now.toUtc().difference(sentAt!.toUtc()) < window;
}

/// The window for [kind]: a workspace note reads the workspace's value, every
/// other kind the platform's (as `edit_message` does).
Duration _editWindow(WidgetRef ref, MessageKind kind) {
  final w = ref.read(messagingWindowsProvider);
  return kind == MessageKind.memberNote ? w.editWindow : w.accountEditWindow;
}

enum _Action { whatsapp, forward, lock, history, delete, star, edit, copy, info }

/// #1824 — what can be done with one message, in every thread: forward
/// it (absent when the author locked it), lock or unlock it (its author
/// only), see what happened to it, and delete it where the thread allows.
///
/// [forwarding] is the space's `messageForwarding` flag; account
/// messages always pass true. With it off, the sheet keeps only the
/// history and the delete.
Future<void> showMessageActions(
  BuildContext context,
  WidgetRef ref,
  MessageRef message, {
  bool forwarding = true,
  Future<void> Function()? onDelete,
  VoidCallback? onChanged,
  VoidCallback? onInfo,
}) async {
  final picked = await showAppSheet<Object>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) => _actionsBody(
      sheet,
      ref,
      message,
      forwarding: forwarding,
      hasInfo: onInfo != null,
      hasDelete: onDelete != null,
    ),
  );
  if (picked == null || !context.mounted) return;
  await _MessageActionRun(
    context,
    ref,
    message,
    onDelete: onDelete,
    whenChanged: onChanged,
    onInfo: onInfo,
  ).run(picked);
}

/// The conversation of [message], as the way to WhatsApp names it.
WhatsappPlace _whatsappPlace(MessageRef message) =>
    (kind: message.contextKind, id: message.contextId, source: message.source);

/// Whether [message] may be taken along to WhatsApp: its conversation offers the way, which its header has asked already,
/// and nobody locked the message.
bool _whatsappOffered(WidgetRef ref, MessageRef message) {
  final way = whatsappHandoverProvider(_whatsappPlace(message));
  return !message.isNotice && !message.noForward && message.body.isNotEmpty && ref.exists(way) &&
      (ref.read(way).value?.state.offered ?? false);
}

Widget _actionsBody(
  BuildContext sheet,
  WidgetRef ref,
  MessageRef message, {
  required bool forwarding,
  required bool hasInfo,
  required bool hasDelete,
}) {
  final l10n = sheet.l10n;
  return MeSheet(
    key: const ValueKey('message-actions-sheet'),
    title: l10n.messengerMessageActions,
    // which message it is about: at the desk the panel stands beside it
    about: message.body.isEmpty
        ? null
        : Text(
            notePlainText(message.body, words: ref.read(noteWordsShownProvider)),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
    child: SingleChildScrollView(
      child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!message.isNotice)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.xs, AppSpacing.md, AppSpacing.sm),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final emoji in kQuickReactions)
                  InkResponse(
                    key: ValueKey('message-react-$emoji'),
                    radius: 24,
                    onTap: () => Navigator.of(sheet).pop((emoji: emoji)),
                    child: Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: message.myReaction == emoji
                            ? Theme.of(sheet).colorScheme.secondaryContainer
                            : null,
                      ),
                      child: Text(emoji, style: Theme.of(sheet).textTheme.headlineSmall),
                    ),
                  ),
              ],
            ),
          ),
        if (!message.isNotice)
          ListTile(
            key: const ValueKey('message-action-star'),
            leading: Icon(message.starred ? Icons.star : Icons.star_outline),
            title: Text(message.starred
                ? (l10n.messengerUnstar)
                : (l10n.messengerStar)),
            onTap: () => Navigator.of(sheet).pop(_Action.star),
          ),
        if (hasInfo)
          ListTile(
            key: const ValueKey('message-action-info'),
            leading: const Icon(Icons.done_all),
            title: Text(l10n.messageInfo),
            onTap: () => Navigator.of(sheet).pop(_Action.info),
          ),
        if (message.body.isNotEmpty && !message.isNotice)
          ListTile(
            key: const ValueKey('message-action-copy'),
            leading: const Icon(Icons.copy_outlined),
            title: Text(l10n.messengerCopy),
            onTap: () => Navigator.of(sheet).pop(_Action.copy),
          ),
        if (message.editableAt(ref.read(clockProvider).now(), _editWindow(ref, message.kind)))
          ListTile(
            key: const ValueKey('message-action-edit'),
            leading: const Icon(Icons.edit_outlined),
            title: Text(l10n.taskWizardEdit),
            onTap: () => Navigator.of(sheet).pop(_Action.edit),
          ),
        if (_whatsappOffered(ref, message))
          ListTile(
            key: const ValueKey('message-action-whatsapp'),
            leading: const Icon(Icons.chat_outlined),
            title: Text(l10n.directoryWhatsapp),
            onTap: () => Navigator.of(sheet).pop(_Action.whatsapp),
          ),
        if (forwarding && !message.noForward)
          ListTile(
            key: const ValueKey('message-action-forward'),
            leading: const Icon(Icons.shortcut),
            title: Text(l10n.messengerForward),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(sheet).pop(_Action.forward),
          ),
        if (forwarding && message.noForward && !message.mine)
          ListTile(
            key: const ValueKey('message-action-locked'),
            leading: const Icon(Icons.lock_outline),
            title: Text(
              l10n.messengerForwardLocked,
            ),
          ),
        if (forwarding && message.mine)
          ListTile(
            key: const ValueKey('message-action-lock'),
            leading: Icon(
              message.noForward
                  ? Icons.lock_open_outlined
                  : Icons.lock_outline,
            ),
            title: Text(
              message.noForward
                  ? (l10n.messengerUnlock)
                  : (l10n.messengerLock),
            ),
            onTap: () => Navigator.of(sheet).pop(_Action.lock),
          ),
        ListTile(
          key: const ValueKey('message-action-history'),
          leading: const Icon(Icons.history),
          title: Text(l10n.messengerHistory),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(sheet).pop(_Action.history),
        ),
        if (hasDelete)
          ListTile(
            key: const ValueKey('message-action-delete'),
            leading: const Icon(Icons.delete_outline),
            title: Text(l10n.messengerDelete),
            onTap: () => Navigator.of(sheet).pop(_Action.delete),
          ),
      ],
      ),
    ),
);
}

/// What the picked row does once the sheet has closed.
class _MessageActionRun {
  const _MessageActionRun(
    this.context,
    this.ref,
    this.message, {
    this.onDelete,
    this.whenChanged,
    this.onInfo,
  });

  final BuildContext context;
  final WidgetRef ref;
  final MessageRef message;
  final Future<void> Function()? onDelete;
  final VoidCallback? whenChanged;
  final VoidCallback? onInfo;

  /// Gives the message my reaction, or takes it back when it is the one picked again.
  Future<void> _reactWith(String emoji) async {
    final ok = await runMessenger(
      context,
      message: 'react to message failed',
      errorText: context.l10n.portalActionFailed,
      action: () => ref.read(messengerActionsProvider(source: message.source)).react(
            message.kind,
            message.messageId,
            emoji == message.myReaction ? null : emoji,
          ),
    );
    if (ok) whenChanged?.call();
  }

  /// Does what was picked in the sheet: a reaction or one of the actions.
  Future<void> run(Object picked) async {
    final l10n = context.l10n;
    final actions = ref.read(messengerActionsProvider(source: message.source));
    if (picked is ({String emoji})) return _reactWith(picked.emoji);
    final action = picked as _Action;
    final failed =
        l10n.portalActionFailed;
    switch (action) {
      case _Action.whatsapp:
        await WhatsappWay(context, ref, _whatsappPlace(message),
            bodies: [(text: message.body, mine: message.mine, locked: message.noForward)]).start();
      case _Action.forward:
        final target = await pickForwardTarget(
          context,
          source: message.source,
          fromKind: message.contextKind,
          fromContextId: message.contextId,
        );
        if (target == null || !context.mounted) return;
        final ok = await runMessenger(
          context,
          message: 'forward message failed',
          errorText: failed,
          action: () => actions.forwardById(
            kind: message.kind,
            messageId: message.messageId,
            target: target,
            locked: message.noForward,
          ),
        );
        if (!ok || !context.mounted) return;
        ref.invalidate(messengerInboxProvider);
        whenChanged?.call();
        AppSnack.success(
          context,
          l10n.messengerForwarded(target.title),
          replace: true,
        );
      case _Action.lock:
        final ok = await runGuarded(
          context,
          domain: 'messages',
          message: 'forward lock failed',
          errorText: failed,
          action: () => actions.setForwardLock(
            message.kind,
            message.messageId,
            locked: !message.noForward,
          ),
        );
        if (ok) whenChanged?.call();
      case _Action.history:
        await showMessageHistory(
          context,
          kind: message.kind,
          messageId: message.messageId,
          source: message.source,
        );
      case _Action.delete:
        await onDelete?.call();
      case _Action.star:
        final ok = await runMessenger(
          context,
          message: 'star message failed',
          errorText: failed,
          action: () =>
              actions.toggleStar(message.kind, message.messageId),
        );
        if (ok) whenChanged?.call();
      case _Action.info:
        onInfo?.call();
      case _Action.copy:
        // a copy leaves the app: it keeps the true names while the page is being filmed too
        await Clipboard.setData(ClipboardData(text: notePlainText(message.body)));
        if (context.mounted) {
          AppSnack.success(context, l10n.paymentCopied,
              replace: true);
        }
      case _Action.edit:
        final text = await showEditMessageDialog(context, message.body);
        if (text == null || text.trim().isEmpty || text.trim() == message.body) {
          return;
        }
        if (!context.mounted) return;
        final ok = await runMessenger(
          context,
          message: 'edit message failed',
          errorText: l10n.messengerEditFailed,
          action: () =>
              actions.edit(message.kind, message.messageId, text.trim()),
        );
        if (ok) whenChanged?.call();
    }
  }
}

/// The way to WhatsApp in the header of a conversation of two in a business. [write] sends what the person wrote down.
Widget businessWhatsappStrip(
  String conversationId, {
  required String who,
  required String? me,
  required List<MemberNote> newest,
  required Future<bool> Function(String body) write,
}) =>
    Consumer(
      builder: (context, ref, _) => WhatsappHandoverStrip(
        place: (kind: MessageContextKind.space, id: conversationId, source: ''),
        who: who,
        business: ref.watch(currentWorkspaceProvider).value?.name ?? '',
        messages: [
          for (final n in newest)
            if (n.notice == null) (text: n.body, mine: n.fromMemberId == me, locked: n.noForward),
        ],
        onWrite: write,
      ),
    );
