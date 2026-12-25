// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2556 -- what is missing from the inbox, over it: one line for every source that did not answer, by the name the person
// knows it by, with the way to ask it again. A source that answered says nothing.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../domain/inbox_composition.dart';
import '../../domain/inbox_sources.dart';
import '../../domain/messenger.dart';
import '../../providers/messenger_providers.dart';

List<Widget> inboxSaid(BuildContext context, WidgetRef ref, AsyncValue<UnifiedInbox> inbox) {
  final l10n = context.l10n, known = inbox.value;
  if (known == null) {
    return [
      if (inbox case AsyncError(:final error))
        ReadFailureBanner(
          error: error,
          retryKey: const ValueKey('unified-inbox-retry'),
          onRetry: () => ref.invalidate(messengerInboxProvider),
        ),
    ];
  }
  String nameOf(InboxSlot slot) => slot.label.isNotEmpty
      ? slot.label
      : slot.role == InboxSourceRole.personalHome
      ? l10n.inboxSourcePersonal
      : l10n.inboxSourceWorkspaces;
  final slots = <InboxSlotState, Map<String, List<InboxSlot>>>{};
  for (final slot in known is ComposedInbox ? known.sources : const <InboxSlot>[]) {
    ((slots[slot.state] ??= {})[nameOf(slot)] ??= []).add(slot);
  }
  void retry(List<InboxSlot> slots) {
    final notifier = ref.read(messengerInboxProvider.notifier);
    for (final slot in slots) {
      notifier.retry(slot.key);
    }
  }

  return [
    // a plain merge names the servers that did not answer
    if (known.unavailable.isNotEmpty)
      MeNotice(
        key: const ValueKey('unified-inbox-unavailable'),
        text: l10n.messengerInboxUnavailable(known.unavailable.join(', ')),
        action: l10n.commonRetry,
        actionKey: const ValueKey('unified-inbox-unavailable-retry'),
        onAction: () => ref.invalidate(messengerInboxProvider),
      ),
    for (final MapEntry(key: name, value: failed) in (slots[InboxSlotState.failed] ?? const {}).entries)
      MeNotice(
        key: ValueKey('inbox-source-failed-$name'),
        text: l10n.inboxSourceFailed(name),
        action: l10n.commonRetry,
        actionKey: ValueKey('inbox-source-retry-$name'),
        onAction: () => retry(failed),
      ),
    for (final MapEntry(key: name, value: away) in (slots[InboxSlotState.unavailable] ?? const {}).entries)
      MeNotice(
        key: ValueKey('inbox-source-unavailable-$name'),
        text: l10n.inboxSourceUnavailable(name),
        action: l10n.commonRetry,
        actionKey: ValueKey('inbox-source-unavailable-retry-$name'),
        onAction: () => retry(away),
      ),
  ];
}
