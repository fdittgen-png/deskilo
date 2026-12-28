// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two sentences the settings say about a WhatsApp group in a dialog: what goes with it when it is deleted, and what to do about its link.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/open_modal.dart';

/// Asks whether the group called [name] may go, and says what goes with it.
Future<bool> askWhatsappGroupDeletion(BuildContext context, String name) async {
  final l10n = context.l10n;
  final sure = await showAppDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(l10n.whatsappGroupDeleteAsk(name)),
      content: Text(l10n.whatsappGroupDeleteWhat),
      actions: [
        TextButton(key: const ValueKey('whatsapp-group-delete-no'), onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
        FilledButton(key: const ValueKey('whatsapp-group-delete-yes'), onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.commonDelete)),
      ],
    ),
  );
  return sure ?? false;
}

/// Says that people outside the group still hold its link, and how to give it a new one.
Future<void> showWhatsappLinkAdvice(BuildContext context) {
  final l10n = context.l10n;
  return showAppDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('whatsapp-group-restricted'),
      scrollable: true,
      title: Text(l10n.whatsappGroupRestrictedTitle),
      content: Text(l10n.whatsappGroupRestrictedAdvice),
      actions: [
        FilledButton(
          key: const ValueKey('whatsapp-group-restricted-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonClose),
        ),
      ],
    ),
  );
}

/// Says who is reminded once the group is no longer for the person, and asks whether they want to say that they are in it.
Future<bool> askWhatsappGroupJoined(BuildContext context) async {
  final l10n = context.l10n;
  final sure = await showAppDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('whatsapp-group-joined-ask'),
      scrollable: true,
      title: Text(l10n.whatsappJoinedAsk),
      content: Text(l10n.whatsappJoinedWho),
      actions: [
        TextButton(key: const ValueKey('whatsapp-group-joined-no'), onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
        FilledButton(key: const ValueKey('whatsapp-group-joined-yes'), onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.whatsappGroupMenuJoined)),
      ],
    ),
  );
  return sure ?? false;
}
