// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ids/request_id.dart';
import '../../../../core/instance/instance_builder.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/phone/phone_entry.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/app_text_field.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/conversation_link.dart';
import '../../domain/messenger.dart';
import '../../providers/conversation_link_providers.dart';
import '../../providers/messenger_providers.dart';
import '../../providers/whatsapp_handover_providers.dart';
import 'refusal_text.dart';
import 'whatsapp_handover_sheet.dart';
import 'whatsapp_share.dart';

/// The address that opens the conversation [place] again, also for the other one: it names the [installation] that holds it
/// and not the way this device reaches it. None where the installation has no name.
@visibleForTesting
String whatsappBackLink(WhatsappPlace place, String? installation) {
  if (installation == null || installation.isEmpty) return '';
  final key = ConversationLink(source: installation, kind: place.kind, contextId: place.id).key;
  return '${InstanceAuthConfig.siteUrl}#/me/messages?${ConversationLink.parameter}=${Uri.encodeQueryComponent(key)}';
}

/// The way from a conversation to WhatsApp: [start] leads to the own number first when it is missing, to the question when
/// the other one has none to show, and else to the sheet with [bodies], the messages with their stored text, the newest first.
class WhatsappWay {
  const WhatsappWay(this.context, this.ref, this.place, {required this.bodies, this.who = '', this.business = ''});

  final BuildContext context;
  final WidgetRef ref;
  final WhatsappPlace place;
  final List<WhatsappMessage> bodies;
  final String who;
  final String business;

  /// Asks the server anew, because the other one may have changed who sees the number, and goes the way it answers. Whoever
  /// has [saved] the own number on the way goes on from there.
  Future<void> start({bool saved = false}) async {
    final l10n = context.l10n;
    final newest = bodies.take(WhatsappHandoverRules.maxAsked).toList();
    final asked = ref.read(clockProvider).now();
    final answer = await _now(ref, place, [for (final m in newest) if (!m.locked) m.id]);
    if (!context.mounted) return;
    ref.invalidate(whatsappHandoverProvider(place));
    // Whoever has just written the number hears why nothing opens, and that it need not be written again.
    if (saved && (answer == null || answer.state == WhatsappState.mineMissing)) {
      AppSnack.info(context, l10n.whatsappSavedTapAgain(l10n.whatsappHandoverGoOn));
      return;
    }
    if (answer == null || !answer.state.offered) return;
    if (answer.state == WhatsappState.mineMissing) {
      return await OwnWhatsappNumber(context, ref, place).write() && context.mounted ? start(saved: true) : null;
    }
    if (answer.state == WhatsappState.theirsMissing) return _ask(mineOpen: answer.mineOpen);
    final link = whatsappBackLink(place, await _installation());
    if (!context.mounted) return;
    // The server says which messages may go along: one of a business that forwards nothing is locked without looking so here.
    final now = [
      for (final m in newest)
        (id: m.id, text: answer.messages[m.id] ?? '', mine: m.mine, locked: !answer.messages.containsKey(m.id)),
    ];
    final went = await showWhatsappHandoverSheet(
      context,
      entry: parsePhone(answer.number),
      who: who,
      along: (
        about: business.isEmpty ? l10n.whatsappHandoverAbout : l10n.whatsappHandoverAboutBusiness(business),
        subject: whatsappSubject(now),
        messages: [for (final m in now) (id: m.id, text: whatsappBody(m.text), mine: m.mine, locked: m.locked)],
        link: link,
      ),
      fresh: (ref, messages) => _now(ref, place, messages),
      asked: asked,
    );
    // Nothing is written into the conversation by that: back here the person is asked whether they went on.
    if (went && context.mounted) ref.read(whatsappReturnsProvider.notifier).left(place);
  }

  /// See [WhatsappFresh]: the answer for [place], asked through the page or the sheet that is open.
  static Future<WhatsappHandover?> _now(WidgetRef ref, WhatsappPlace place, List<String> messages) =>
      ref.read(messengerActionsProvider(source: place.source)).whatsappHandover(place.kind, place.id, messages: messages);

  /// The id of the installation that holds the conversation, or null when nobody can say.
  Future<String?> _installation() async {
    try {
      return await readForTap(ref, conversationInstallationProvider(place.source).future);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('messages', 'whatsapp link without its installation', error: e, stackTrace: st);
      return null;
    }
  }

  /// Offers to ask the other one for a number, and to share the own one with them unless it is open to them ([mineOpen]).
  /// The question is one ordinary message.
  Future<void> _ask({required bool mineOpen}) async {
    final l10n = context.l10n;
    final chosen = await showAppDialog<WhatsappAsk>(
        context: context, builder: (_) => WhatsappAskDialog(who: who, mineOpen: mineOpen));
    if (chosen == null || !context.mounted) return;
    final share = chosen == WhatsappAsk.shareAndAsk;
    // Shared first: the message says that it is, and a question that was asked this week already does not undo it.
    if (share && !await OwnWhatsappNumber(context, ref, place).share(on: true)) return;
    if (!context.mounted) return;
    // The account of the person: the settings of a business have no field for the number.
    const link = '${InstanceAuthConfig.siteUrl}#${Routes.meTabMe}';
    await runMessenger(
      context,
      message: 'ask for a whatsapp number failed',
      errorText: l10n.portalActionFailed,
      action: () => ref.read(messengerActionsProvider(source: place.source)).askForWhatsapp(
            place.kind,
            place.id,
            share ? l10n.whatsappShareAskMessage(link) : l10n.whatsappHandoverAskMessage(link),
            requestId: newRequestId(),
          ),
    );
  }
}

/// The last line of the header of a conversation of two: **Go on in WhatsApp**, that the own number is shared with the other
/// one, and once after the return the question whether the person went on there. Nothing where the business switched WhatsApp
/// off, or where the server does not know the question.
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

  /// Leaves the line "went on in WhatsApp", because the person said so.
  Future<void> _note(BuildContext context, WidgetRef ref) {
    ref.read(whatsappReturnsProvider.notifier).done(place);
    return runMessenger(
      context,
      message: 'whatsapp note not written',
      errorText: context.l10n.portalActionFailed,
      action: () => ref.read(messengerActionsProvider(source: place.source)).noteWhatsappHandover(place.kind, place.id),
    );
  }

  /// Leaves the line as well, and opens a field that begins with "From WhatsApp:"; only what the person then sends is sent.
  Future<void> _write(BuildContext context, WidgetRef ref) async {
    final empty = context.l10n.whatsappHandoverAgreedPrefix.trim();
    await _note(context, ref);
    if (!context.mounted) return;
    final body = await showAppDialog<String>(context: context, builder: (_) => const WhatsappAgreedDialog());
    if (body != null && body.isNotEmpty && body != empty) await onWrite(body);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!whatsappPlaceOffers(place)) return const SizedBox.shrink();
    final answer = ref.watch(whatsappHandoverProvider(place)).value;
    if (answer == null || !answer.state.offered) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Wrap(
        spacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton.icon(
            key: const ValueKey('whatsapp-handover'),
            icon: const Icon(Icons.chat_outlined),
            label: Text(context.l10n.whatsappHandoverGoOn),
            onPressed: () => unawaited(WhatsappWay(context, ref, place, bodies: messages, who: who, business: business).start()),
          ),
          if (answer.mineShared) WhatsappSharedMark(place: place, who: who),
          if (ref.watch(whatsappReturnsProvider).contains(place)) ..._question(context, ref),
        ],
      ),
    );
  }

  /// "Did you go on in WhatsApp?" with its two answers, and a cross that leaves no trace.
  List<Widget> _question(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return [
      Text(l10n.whatsappReturnQuestion, key: const ValueKey('whatsapp-returned')),
      TextButton(
        key: const ValueKey('whatsapp-returned-yes'),
        onPressed: () => unawaited(_note(context, ref)),
        child: Text(l10n.whatsappReturnYes),
      ),
      TextButton.icon(
        key: const ValueKey('whatsapp-agreed'),
        icon: const Icon(Icons.edit_note),
        label: Text(l10n.whatsappHandoverAgreed),
        onPressed: () => unawaited(_write(context, ref)),
      ),
      IconButton(
        key: const ValueKey('whatsapp-returned-close'),
        tooltip: l10n.commonClose,
        icon: const Icon(Icons.close),
        onPressed: () => ref.read(whatsappReturnsProvider.notifier).done(place),
      ),
    ];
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
