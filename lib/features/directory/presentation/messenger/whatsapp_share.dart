// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/messenger.dart';
import '../../providers/messenger_providers.dart';
import '../../providers/whatsapp_handover_providers.dart';
import 'refusal_text.dart';

/// The page on which the own WhatsApp number is written.
const whatsappNumberRoute = '/settings';

/// Shares the own number with the other one of [place], or takes it back; whether that is done. A person without a number is
/// led to where it is written first, and the way goes on when they come back with one.
Future<bool> shareWhatsappNumber(BuildContext context, WidgetRef ref, WhatsappPlace place, {required bool on}) async {
  final answer = whatsappHandoverProvider(place);
  if (on && ref.read(answer).value?.state == WhatsappState.mineMissing) {
    await context.push(whatsappNumberRoute);
    if (!context.mounted) return false;
    final now = await ref.refresh(answer.future);
    if (!context.mounted || now == null || now.state == WhatsappState.mineMissing) return false;
  }
  final done = await runMessenger(
    context,
    message: 'share a whatsapp number failed',
    errorText: context.l10n.portalActionFailed,
    action: () => ref.read(messengerActionsProvider(source: place.source)).shareWhatsapp(place.kind, place.id, on: on),
  );
  if (context.mounted) {
    ref
      ..invalidate(answer)
      ..invalidate(whatsappSharesProvider);
  }
  return done;
}

/// What a person chose when the other one has no number to show.
enum WhatsappAsk { shareAndAsk, askOnly }

/// Offers to ask the other one for a number, and to share the own one with them at the same time unless they see it already.
@visibleForTesting
class WhatsappAskDialog extends StatelessWidget {
  const WhatsappAskDialog({super.key, required this.who, required this.mineOpen});

  final String who;

  /// Whether the other one sees the own number already.
  final bool mineOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = who.isEmpty ? l10n.blockedUnnamed : who;
    return AlertDialog(
      key: const ValueKey('whatsapp-ask-dialog'),
      scrollable: true,
      title: Text(l10n.whatsappHandoverAskTitle),
      content: Text([l10n.whatsappHandoverAskBody, if (!mineOpen) l10n.whatsappShareAskBody(name)].join('\n\n')),
      actions: [
        TextButton(
          key: const ValueKey('whatsapp-ask-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        TextButton(
          key: const ValueKey('whatsapp-ask-send'),
          onPressed: () => Navigator.of(context).pop(WhatsappAsk.askOnly),
          child: Text(mineOpen ? l10n.whatsappHandoverAskSend : l10n.whatsappAskOnly),
        ),
        if (!mineOpen)
          FilledButton(
            key: const ValueKey('whatsapp-ask-share'),
            onPressed: () => Navigator.of(context).pop(WhatsappAsk.shareAndAsk),
            child: Text(l10n.whatsappShareAndAsk(name)),
          ),
      ],
    );
  }
}

/// Says that the own number is shared with [who] alone, and what that means; true when the person takes it back.
@visibleForTesting
class WhatsappSharedDialog extends StatelessWidget {
  const WhatsappSharedDialog({super.key, required this.who});

  final String who;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      key: const ValueKey('whatsapp-shared-dialog'),
      scrollable: true,
      title: Text(l10n.whatsappShared),
      content: Text(l10n.whatsappSharedBody(who.isEmpty ? l10n.blockedUnnamed : who)),
      actions: [
        TextButton(
          key: const ValueKey('whatsapp-shared-end'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.whatsappTakeBack),
        ),
        FilledButton(
          key: const ValueKey('whatsapp-shared-close'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonClose),
        ),
      ],
    );
  }
}

/// In the head of a conversation: that the own number is shared with [who] alone, and the way to take it back.
class WhatsappSharedMark extends ConsumerWidget {
  const WhatsappSharedMark({super.key, required this.place, required this.who});

  final WhatsappPlace place;
  final String who;

  /// Shows with whom the number is shared, and takes it back when the person says so.
  Future<void> _show(BuildContext context, WidgetRef ref) async {
    final end = await showAppDialog<bool>(context: context, builder: (_) => WhatsappSharedDialog(who: who));
    if (end == true && context.mounted) await shareWhatsappNumber(context, ref, place, on: false);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton.icon(
        key: const ValueKey('whatsapp-shared'),
        icon: const Icon(Icons.contact_phone_outlined),
        label: Text(context.l10n.whatsappShared),
        onPressed: () => unawaited(_show(context, ref)),
      );
}

/// Above the input field of a conversation whose other one asked for the own number: share it with them, or not now. Nothing
/// where nobody asked, where the number is open to them already, or before the conversation exists.
class WhatsappAskedBar extends ConsumerWidget {
  const WhatsappAskedBar({super.key, required this.place, required this.who});

  final WhatsappPlace place;
  final String who;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!whatsappPlaceOffers(place)) return const SizedBox.shrink();
    final answer = ref.watch(whatsappHandoverProvider(place)).value;
    if (answer == null || !answer.asked || ref.watch(whatsappNotNowProvider).contains(place)) return const SizedBox.shrink();
    final l10n = context.l10n;
    final name = who.isEmpty ? l10n.blockedUnnamed : who;
    return Padding(
      key: const ValueKey('whatsapp-asked'),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.whatsappAsked(name)),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              FilledButton.tonal(
                key: const ValueKey('whatsapp-asked-share'),
                onPressed: () => unawaited(shareWhatsappNumber(context, ref, place, on: true)),
                child: Text(l10n.whatsappShareWith(name)),
              ),
              TextButton(
                key: const ValueKey('whatsapp-asked-not-now'),
                onPressed: () => ref.read(whatsappNotNowProvider.notifier).put(place),
                child: Text(l10n.whatsappNotNow),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
