// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart' show clockProvider;
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/row_menu.dart';
import '../../../directory/domain/message_marks.dart';
import '../../../directory/presentation/messenger/message_marks.dart';
import '../../../directory/presentation/messenger/reaction_strip.dart';
import '../../domain/member_note.dart';
import '../../domain/member_note_refs.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/workspace_providers.dart';
import 'member_note_actions.dart';
import 'member_note_body.dart';
import 'message_tile.dart';
import 'note_check.dart';

/// One chat bubble (#687), lifted out of conversation_sheet.dart so the
/// group thread renders messages exactly as the 1:1 sheet always has.
///
/// Two renderers for the same bubble is how a group's messages end up
/// looking subtly unlike a direct one — different padding, a reference
/// link that resolves in one and not the other.
///
/// #798 — the two swipes everyone already knows from their phone:
/// RIGHT quotes the message into the composer, LEFT takes it back while
/// it is still unread.
///
/// #3611 — the message menu (⋯ beside the bubble, a right click, a long
/// press, the context-menu key) holds the same quote and delete the
/// swipes start, so a mouse and a keyboard reach both.
class ConversationBubble extends ConsumerWidget {
  const ConversationBubble({
    super.key,
    required this.note,
    required this.mine,
    this.senderName,
    this.onQuote,
    this.timeOnly = false,
    this.onQuoteTap,
    this.onActions,
    this.marks = MessageMarks.none,
    this.onReact,
    this.mentions = const {},
    this.selfIds = const {},
    this.color,
    this.follows = false,
  });

  /// The colour of its business, where the page around the thread knows one (Me's messenger).
  final Color? color;

  /// Whether it follows another message of the same person.
  final bool follows;

  /// #2216 — my member id, so a mention of me stands out.
  final Set<String> selfIds;

  /// Names of a group's members, for `@Name` highlighting (0383).
  final Set<String> mentions;

  final MemberNote note;

  /// Reactions, stars and edits of the thread (0382).
  final MessageMarks marks;
  final ValueChanged<String>? onReact;

  /// #1824 — forward, lock, "What happened": offered when the workspace
  /// has `messageForwarding` on. Null keeps the bubble as it was.
  final VoidCallback? onActions;
  final bool mine;

  /// #821 — the stamp shows the TIME alone; the thread's day separators
  /// carry the date.
  final bool timeOnly;

  /// #821 — tapping the quoted block scrolls to the original.
  final ValueChanged<String>? onQuoteTap;

  /// Named above the bubble in a GROUP, where "ok" from nobody in
  /// particular is unreadable. Null in a direct thread: there is only
  /// one person it could be from, and saying so every time is noise.
  final String? senderName;

  /// Swipe-right target (#798). Null where the surface has no composer
  /// to quote INTO — the bubble then keeps the plain long-press menu.
  final ValueChanged<MemberNote>? onQuote;

  /// A message can be taken back while it is still UNREAD, and only by
  /// the person who wrote it.
  ///
  /// The read stamp is the whole rule: once someone has read it, the
  /// words have landed and a delete would only hide the evidence from
  /// one side of a conversation the other still remembers. The server
  /// re-checks; this decides what the gesture OFFERS.
  bool get _deletableUnread => mine && note.readAt == null;

  /// The message's actions, once, for the menu and the swipes alike.
  /// Quoting belongs to the gestures feature; deleting is always offered
  /// (both sides of a direct conversation may delete, the server
  /// re-checks); the forward/lock sheet is the last entry when offered.
  List<RowAction> _actions(BuildContext context, WidgetRef ref,
      {required bool gestures}) {
    final l10n = context.l10n;
    final quote = onQuote;
    final more = onActions;
    return [
      if (gestures && quote != null)
        RowAction(
          id: 'quote',
          label: l10n.memberNoteQuote,
          icon: Icons.format_quote_outlined,
          // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
          onSelected: () => quote(note),
        ),
      RowAction(
        id: 'delete',
        label: l10n.memberNoteDelete,
        icon: Icons.delete_outline,
        destructive: true,
        // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
        onSelected: () => deleteMemberNoteGuarded(context, ref, note),
      ),
      if (more != null)
        RowAction(
          id: 'actions',
          label: l10n.messengerMessageActions,
          icon: Icons.more_horiz,
          // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
          onSelected: more,
        ),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      LayoutBuilder(builder: (context, room) => _line(context, ref, room.maxWidth));

  Widget _line(BuildContext context, WidgetRef ref, double room) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final gestures = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.messageGestures);
    final actions = _actions(context, ref, gestures: gestures);
    final bubble = _withMenu(context, actions, _bubble(context, ref, room));
    if (!gestures) return bubble;
    RowAction? action(String id) =>
        actions.where((a) => a.id == id).firstOrNull;
    // parity: bubble-actions-
    return Dismissible(
      key: ValueKey('swipe-${note.id}'),
      // Both swipes ACT and put the bubble back — nothing here is a
      // list removal, and a message that vanishes before its own
      // confirmation dialog is answered is a lie about what happened.
      direction: onQuote == null
          ? DismissDirection.endToStart
          : DismissDirection.horizontal,
      // A reply is a flick — the gesture people make without thinking,
      // and the default 40% of the width is a shove. Taking a message
      // back is the opposite: deliberate, so it keeps a longer pull
      // before the confirmation even appears.
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.2,
        DismissDirection.endToStart: 0.35,
      },
      background: _swipeHint(
        theme,
        alignment: Alignment.centerLeft,
        icon: Icons.reply,
        color: theme.colorScheme.primary,
      ),
      secondaryBackground: _swipeHint(
        theme,
        alignment: Alignment.centerRight,
        icon: _deletableUnread ? Icons.delete_outline : Icons.lock_outline,
        color: _deletableUnread
            ? theme.colorScheme.error
            : theme.colorScheme.outline,
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          await action('quote')?.onSelected();
          return false;
        }
        if (!_deletableUnread) {
          // Saying WHY beats a swipe that springs back for no visible
          // reason — the two causes are different and both actionable.
          AppSnack.info(
            context,
            mine
                ? (l10n.memberNoteDeleteRead)
                : (l10n.memberNoteDeleteNotMine),
            replace: true,
          );
          return false;
        }
        await action('delete')?.onSelected();
        return false;
      },
      child: bubble,
    );
  }

  Widget _swipeHint(
    ThemeData theme, {
    required Alignment alignment,
    required IconData icon,
    required Color color,
  }) =>
      Container(
        alignment: alignment,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: Icon(icon, color: color),
      );

  /// #1824 — the ⋯ stands BESIDE the bubble, never inside it: the bubble's long press must not land on a button's
  /// tooltip. It comes with a mouse and with the keyboard; a finger holds the message.
  Widget _withMenu(BuildContext context, List<RowAction> actions, Widget core) => Align(
    alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
    child: RowMenu(
      actions: actions,
      keyPrefix: 'bubble-menu-${note.id}',
      buttonKey: ValueKey('bubble-actions-${note.id}'),
      tooltip: context.l10n.messengerMessageActions,
      button: RowMenuButton.onHover,
      buttonFirst: mine,
      expand: false,
      focusable: true,
      child: core,
    ),
  );

  Widget _bubble(BuildContext context, WidgetRef ref, double room) {
    final l10n = context.l10n, theme = Theme.of(context), ink = theme.colorScheme.onSurface;
    final quiet = MessageTile.quietOf(context), id = note.id, origin = note.forwardedFrom, onQuoteTap = this.onQuoteTap;
    final split = splitLeadingQuote(note.body), quote = split.quote;
    return MessageTile(
      key: ValueKey('bubble-$id'),
      mine: mine,
      widest: MessageTile.widestIn(room),
      color: color,
      follows: follows,
      author: senderName,
      before: [
        if (quote != null)
          _QuotedBlock(
            key: const ValueKey('conversation-bubble-quoted-block'),
            quote: quote,
            foreground: ink,
            onTap: onQuoteTap == null ? null : () => onQuoteTap(quote.id),
          ),
        if (origin != null) ForwardOriginLine(key: ValueKey('forward-origin-$id'), origin: origin, color: quiet),
      ],
      words: MemberNoteBody(
        body: split.rest,
        style: theme.textTheme.bodyMedium?.copyWith(color: ink),
        linkColor: mine ? ink : null,
        mentions: mentions,
        selfIds: selfIds,
      ),
      after: [ReactionStrip(messageId: id, reactions: marks.reactions[id] ?? const [], onReact: onReact)],
      signs: [
        if (marks.starred.contains(id)) MessageSign(key: ValueKey('note-starred-$id'), Icons.star),
        if (marks.edited.contains(id)) MessageEdited(key: ValueKey('note-edited-$id'), l10n.messengerEdited),
        if (note.noForward) MessageSign(key: ValueKey('note-locked-$id'), Icons.lock_outline),
      ],
      time: timeOnly
          ? ref.watch(appFormatProvider).time(note.createdAt)
          : appFormatOf(context).stamp(
              note.createdAt,
              now: ProviderScope.containerOf(context, listen: false).read(clockProvider).now(),
            ),
      receipt: mine ? NoteCheck(note: note, unreadColor: quiet) : null,
    );
  }
}

/// The quoted message above a reply — a tinted block with the accent bar
/// every chat app uses, so a reply reads as a reply at a glance.
class _QuotedBlock extends ConsumerWidget {
  const _QuotedBlock({
    super.key,
    required this.quote,
    required this.foreground,
    this.onTap,
  });

  final NoteQuoteRef quote;
  final Color foreground;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return GestureDetector(
      key: const ValueKey('conversation-bubble-gesture-detector'),
      onTap: onTap,
      child: Container(
      key: ValueKey('quote-${quote.id}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: foreground.withValues(alpha: .08),
        borderRadius: AppRadius.smAll,
        border: Border(
          left: BorderSide(color: foreground.withValues(alpha: .5), width: 3),
        ),
      ),
      child: Text(
        (ref.watch(noteWordsShownProvider) ?? storedNoteWords)(quote),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(
          color: foreground.withValues(alpha: .8),
          fontStyle: FontStyle.italic,
        ),
      ),
    ),
    );
  }
}
