// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../directory/presentation/messenger/space_inquiries_screen.dart';
import '../../../directory/providers/messenger_providers.dart';
import '../../../events/presentation/attention_words.dart';
import '../../../events/presentation/screens/events_screen.dart';
import '../../../events/providers/attention_providers.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/application_requests_entry.dart';

part 'inbox_screen.g.dart';

/// The two faces of the inbox (#702; Members left again in #707 for
/// its own bottom-bar destination — a roster is consulted, not
/// received, and an inbox tab put it behind the wrong door).
enum InboxTab { chats, alerts }

/// Which face is showing — a provider rather than local state so a deep
/// link (a notification tap, `/events`, "see who is in today") can put
/// the inbox on the right tab before it is built.
///
/// KeepAlive, like [PlanFocusController] and for the same reason: the
/// inbox lives in the shell's indexed stack, so a request made from
/// another tab has to survive until the switch delivers it.
@Riverpod(keepAlive: true)
class InboxTabController extends _$InboxTabController {
  @override
  InboxTab build() => InboxTab.chats;

  void show(InboxTab tab) => state = tab;
}

/// THE INBOX (#702) — everything addressed to you, in one place:
/// conversations and workspace alerts.
///
/// They were two destinations answering the same question — "is there
/// anything for me?" — from two corners of the app: the Messages tab and
/// the app-bar bell. ONE HOME EACH is the rule this inherits from #687:
/// a thing that lives in two places is a thing you can mark read in one
/// and still see unread in the other. The bell survives (#707) as a
/// SHORTCUT onto the Événements face — same tab, same read state — so
/// the pending count stays visible from every screen without the alerts
/// living anywhere else.
///
/// GATED, NOT INVENTED. Alerts ride the existing `eventsTab` feature,
/// exactly as the bell does. A workspace that turned it off sees no tab
/// bar at all, because a one-tab bar is chrome that says nothing.
///
/// An [IndexedStack], not a [TabBarView]: each face keeps its scroll
/// position, its filter chips and its search box while you look at
/// another, and no second horizontal [Scrollable] lands over lists that
/// tests and users already scroll vertically.
class InboxScreen extends ConsumerWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const Scaffold(body: InboxFace());
  }
}

/// What the workspace itself addresses to a person: its alerts, the
/// requests sent to it and one door to the messenger. One widget, shown
/// by the inbox destination AND as the calendar's Alerts view (the
/// calendar is where alerts and events live now), so the two can never
/// differ.
class InboxFace extends ConsumerWidget {
  const InboxFace({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final features = ref.watch(enabledFeaturesSyncProvider);
    final alerts = features.contains(WorkspaceFeature.eventsTab);
    // Discussions live in the messenger of the Me space; this keeps what
    // belongs to the workspace itself.
    if (!alerts) {
      return const Column(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Wrap(spacing: AppSpacing.xs, children: _doors),
          ),
          Spacer(),
        ],
      );
    }
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AlertsHeader(),
        Expanded(child: EventsScreen(links: _doors)),
      ],
    );
  }
}

/// The ways out of this page: the messenger and the requests addressed to this workspace. They stand after the alerts.
const _doors = <Widget>[_MessengerDoor(), ApplicationRequestsEntry(compact: false), SpaceInquiriesEntry()];

/// The face's title, with the number the button in the bar shows and what it is made of.
class _AlertsHeader extends ConsumerWidget {
  const _AlertsHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final features = ref.watch(enabledFeaturesSyncProvider);
    final attention = ref.watch(shownAttentionProvider);
    final total = attention.total;
    final label = features.contains(WorkspaceFeature.messagesHub)
        ? (l10n.inboxAlertsTab)
        : (l10n.tabEvents);
    return Padding(
      key: const ValueKey('inbox-tab-alerts'),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      child: Wrap(
        spacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(label, style: Theme.of(context).textTheme.titleSmall),
          if (total > 0) ...[
            Badge.count(count: total, maxCount: 99),
            Text(
              attentionWords(l10n, attention),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// The door from the workspace to the messenger (Me › Messages), with the unread count.
class _MessengerDoor extends ConsumerWidget {
  const _MessengerDoor();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(messengerInboxProvider);
    final unread = inbox.isReloading ? 0 : inbox.value?.unread ?? 0;
    const icon = Icon(Icons.forum_outlined);
    return TextButton.icon(
      key: const ValueKey('inbox-messenger-door'),
      // pushed over the alerts, so going back returns to them
      onPressed: () => context.push(Routes.meTabMessages),
      icon: unread > 0 ? Badge.count(count: unread, maxCount: 99, child: icon) : icon,
      label: Text(context.l10n.inboxMessengerDoor),
    );
  }
}

/// Opens the inbox on [tab] from anywhere (a notification tap, a link,
/// the `/events` path that used to be its own screen).
void openInbox(WidgetRef ref, InboxTab tab) =>
    ref.read(inboxTabControllerProvider.notifier).show(tab);
