// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/ids/request_id.dart';
import '../../../../core/instance/instance_builder.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/phone/phone_entry.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_text_field.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/conversation_link.dart';
import '../../domain/whatsapp_handover.dart';
import '../../providers/messenger_providers.dart';
import '../../providers/whatsapp_handover_providers.dart';
import 'refusal_text.dart';
import 'whatsapp_handover_sheet.dart';

/// The page on which the own WhatsApp number is written.
const _numberRoute = '/settings';

/// The address that opens the conversation [place] again. None for a conversation another installation holds: its name on
/// this device means nothing on the device of the other one.
@visibleForTesting
String whatsappBackLink(WhatsappPlace place) {
  if (place.source.isNotEmpty) return '';
  final key = ConversationLink(source: '', kind: place.kind, contextId: place.id).key;
  return '${InstanceAuthConfig.siteUrl}#/me/messages?${ConversationLink.parameter}=${Uri.encodeQueryComponent(key)}';
}

/// The way from a conversation to WhatsApp: [start] leads to the own number when it is missing, to the question when the
/// other one has none to show, and else to the sheet with [bodies], the messages with their stored text, the newest first.
class WhatsappWay {
  const WhatsappWay(this.context, this.ref, this.place, {required this.bodies, this.who = '', this.business = ''});

  final BuildContext context;
  final WidgetRef ref;
  final WhatsappPlace place;
  final List<WhatsappMessage> bodies;
  final String who;
  final String business;

  /// Asks the server anew, because the other one may have changed who sees the number, and goes the way it answers.
  Future<void> start() async {
    final l10n = context.l10n;
    final answer = await ref.refresh(whatsappHandoverProvider(place).future);
    if (!context.mounted || answer == null || !answer.state.offered) return;
    if (answer.state == WhatsappState.mineMissing) {
      await context.push(_numberRoute);
      if (context.mounted) ref.invalidate(whatsappHandoverProvider(place));
      return;
    }
    if (answer.state == WhatsappState.theirsMissing) return _ask();
    final subject = whatsappSubject(bodies);
    final opened = await showWhatsappHandoverSheet(
      context,
      entry: parsePhone(answer.number),
      who: who,
      about: [
        if (business.isEmpty) l10n.whatsappHandoverAbout else l10n.whatsappHandoverAboutBusiness(business),
        if (subject.isNotEmpty) subject,
      ].join(' · '),
      messages: [for (final m in bodies) (text: whatsappBody(m.text), mine: m.mine, locked: m.locked)],
      link: whatsappBackLink(place),
    );
    if (!opened) return;
    ref.read(whatsappReturnsProvider.notifier).left(place);
    try {
      await ref.read(messengerActionsProvider(source: place.source)).noteWhatsappHandover(place.kind, place.id);
    } on Object catch (e, st) {
      // WhatsApp is open already; a missing line is no reason to disturb.
      TraceLogger.instance.warn('messages', 'whatsapp note not written', error: e, stackTrace: st);
    }
  }

  /// Offers to ask the other one for a number, and asks with one ordinary message.
  Future<void> _ask() async {
    final l10n = context.l10n;
    final yes = await showAppDialog<bool>(context: context, builder: (_) => const WhatsappAskDialog());
    if (yes != true || !context.mounted) return;
    await runMessenger(
      context,
      message: 'ask for a whatsapp number failed',
      errorText: l10n.portalActionFailed,
      action: () => ref.read(messengerActionsProvider(source: place.source)).askForWhatsapp(
            place.kind,
            place.id,
            l10n.whatsappHandoverAskMessage('${InstanceAuthConfig.siteUrl}#$_numberRoute'),
            requestId: newRequestId(),
          ),
    );
  }
}

/// The last line of the header of a conversation of two: **Go on in WhatsApp**, and once after the return the offer to write
/// down what was agreed. Nothing where the business switched WhatsApp off, or where the server does not know the question.
class WhatsappHandoverStrip extends ConsumerWidget {
  const WhatsappHandoverStrip({
    super.key,
    required this.place,
    required this.who,
    required this.messages,
    required this.onWrite,
    this.business = '',
  });

  final WhatsappPlace place;
  final String who;
  final String business;

  /// The messages with their stored text, the newest first, without the lines of the app.
  final List<WhatsappMessage> messages;

  /// Sends what the person wrote down; the strip never sends by itself.
  final Future<bool> Function(String body) onWrite;

  /// Opens a field that begins with "From WhatsApp:", and sends only what the person then sends.
  Future<void> _write(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    ref.read(whatsappReturnsProvider.notifier).done(place);
    final body = await showAppDialog<String>(context: context, builder: (_) => const WhatsappAgreedDialog());
    if (body != null && body.isNotEmpty && body != l10n.whatsappHandoverAgreedPrefix.trim()) await onWrite(body);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final answer = ref.watch(whatsappHandoverProvider(place)).value;
    if (answer == null || !answer.state.offered) return const SizedBox.shrink();
    final l10n = context.l10n;
    final back = ref.watch(whatsappReturnsProvider).contains(place);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Wrap(
        spacing: AppSpacing.sm,
        children: [
          TextButton.icon(
            key: const ValueKey('whatsapp-handover'),
            icon: const Icon(Icons.chat_outlined),
            label: Text(l10n.whatsappHandoverGoOn),
            onPressed: () => unawaited(WhatsappWay(context, ref, place, bodies: messages, who: who, business: business).start()),
          ),
          if (back)
            TextButton.icon(
              key: const ValueKey('whatsapp-agreed'),
              icon: const Icon(Icons.edit_note),
              label: Text(l10n.whatsappHandoverAgreed),
              onPressed: () => unawaited(_write(context, ref)),
            ),
        ],
      ),
    );
  }
}

/// Offers to ask the other one for a number; true when the person says so.
@visibleForTesting
class WhatsappAskDialog extends StatelessWidget {
  const WhatsappAskDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      key: const ValueKey('whatsapp-ask-dialog'),
      scrollable: true,
      title: Text(l10n.whatsappHandoverAskTitle),
      content: Text(l10n.whatsappHandoverAskBody),
      actions: [
        TextButton(
          key: const ValueKey('whatsapp-ask-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('whatsapp-ask-send'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.whatsappHandoverAskSend),
        ),
      ],
    );
  }
}

/// The field for what was agreed in WhatsApp; answers the words the person sends, or nothing.
@visibleForTesting
class WhatsappAgreedDialog extends StatefulWidget {
  const WhatsappAgreedDialog({super.key});

  @override
  State<WhatsappAgreedDialog> createState() => _WhatsappAgreedDialogState();
}

class _WhatsappAgreedDialogState extends State<WhatsappAgreedDialog> {
  late final _field = TextEditingController(text: context.l10n.whatsappHandoverAgreedPrefix);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.whatsappHandoverAgreed),
      content: AppTextField(
        key: const ValueKey('whatsapp-agreed-field'),
        controller: _field,
        label: '',
        autofocus: true,
        minLines: 2,
        maxLines: 6,
      ),
      actions: [
        TextButton(
          key: const ValueKey('whatsapp-agreed-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('whatsapp-agreed-send'),
          onPressed: () => Navigator.of(context).pop(_field.text.trim()),
          child: Text(l10n.whatsappHandoverAskSend),
        ),
      ],
    );
  }
}
