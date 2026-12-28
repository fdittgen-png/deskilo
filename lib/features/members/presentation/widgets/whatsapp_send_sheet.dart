// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet that takes a text to a WhatsApp group: WhatsApp takes no text with an invitation, so the text is copied first and pasted there.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../directory/domain/whatsapp_draft.dart';
import '../../../directory/domain/whatsapp_handover.dart' show WhatsappHandoverRules;
import '../../application/whatsapp_group_commands.dart';
import '../../domain/whatsapp_group.dart';
import 'whatsapp_group_actions.dart';

/// What the sheet starts with: the [groups] to choose from with the one offered first in front, what the text is [about], and the
/// [link] back. Not everybody of a group may open the page behind it, and the sheet says so.
typedef WhatsappSending = ({String workspaceId, List<WhatsappAudienceChoice> groups, String about, String link});

/// The conversation whose last messages can go along: [newest] are their ids, the newest first.
typedef WhatsappSendingMessages = ({String conversationId, List<String> newest});

/// One way to begin the text: how the choice of it is called, and the first line.
typedef WhatsappSendingText = ({String label, String about});

/// Opens the sheet for [sending]; with more than one of [texts] the person chooses how the text begins.
Future<void> showWhatsappSendSheet(
  BuildContext context,
  WhatsappSending sending, {
  WhatsappSendingMessages? messages,
  List<WhatsappSendingText> texts = const [],
}) =>
    showTask<void>(context, size: TaskSize.standard, builder: (_) => _WhatsappSendSheet(sending: sending, messages: messages, texts: texts));

/// What the sheet says after a step.
enum _Said { copied, notCopied, changed, notAsked }

/// The text to change, the last messages when they are asked for, and the two steps: copy the text, open WhatsApp.
class _WhatsappSendSheet extends ConsumerStatefulWidget {
  const _WhatsappSendSheet({required this.sending, this.messages, this.texts = const []});

  final WhatsappSending sending;
  final WhatsappSendingMessages? messages;
  final List<WhatsappSendingText> texts;

  /// How many of the last messages can go along.
  static const mostMessages = 3;

  @override
  ConsumerState<_WhatsappSendSheet> createState() => _WhatsappSendSheetState();
}

class _WhatsappSendSheetState extends ConsumerState<_WhatsappSendSheet> {
  late final _draft = WhatsappDraft(about: widget.sending.about, link: widget.sending.link);
  late final _text = TextEditingController(text: _draft.start(const {}));
  late String _group = widget.sending.groups.first.id;

  /// How many of the last messages the person takes along; none until they say so.
  int _count = 0;

  /// The words that stand in the text, by their message, the oldest first.
  Map<String, String> _quoted = const {};
  bool _busy = false;
  _Said? _said;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Which of the ways to begin was chosen last.
  int _begun = 0;

  /// Begins the text the way [which] says; a first line the person changed stays theirs.
  void _begin(int which) => setState(() {
    _said = null;
    _begun = which;
    final begins = WhatsappDraft(about: widget.texts[which].about).about;
    _text.text = _text.text.replaceFirst(_draft.about, begins);
    _draft.about = begins;
  });

  /// The words of the last [count] messages that may go along, the oldest first; null when the server could not be asked.
  Future<Map<String, String>?> _ask(int count) async {
    final messages = widget.messages;
    if (messages == null || count == 0) return const {};
    try {
      final last = messages.newest.take(count).toList();
      final words = await ref.read(whatsappGroupCommandsProvider).wordsAlong(messages.conversationId, last);
      return {for (final id in last.reversed) id: ?words[id]};
    } on Object catch (e, st) {
      TraceLogger.instance.warn('messages', 'last messages not read for WhatsApp', error: e, stackTrace: st);
      return null;
    }
  }

  /// Does one [step] at a time, with the buttons off meanwhile, and then says what it answers.
  Future<void> _during(Future<_Said?> Function() step) async {
    if (_busy) return;
    setState(() => _busy = true);
    final said = await step();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _said = said;
    });
  }

  /// Puts [words] into the text in place of those that stood there.
  void _requote(Map<String, String> words) {
    _quoted = words;
    _text.text = _draft.requote(_text.text, words);
  }

  /// Takes the last [count] messages along, or none.
  Future<void> _take(int count) => _during(() async {
    final words = await _ask(count);
    if (words == null) return _Said.notAsked;
    if (!mounted) return null;
    _count = count;
    _requote(words);
    return null;
  });

  /// Copies the text. Messages that go along are asked for once more: one that was locked or deleted since leaves the text, and the
  /// person looks at it again before anything is copied.
  Future<void> _copy() => _during(() async {
    final words = await _ask(_count);
    if (words == null) return _Said.notAsked;
    if (!mounted) return null;
    if (words.toString() != _quoted.toString()) {
      _requote(words);
      return _Said.changed;
    }
    try {
      await Clipboard.setData(ClipboardData(text: _text.text));
      return _Said.copied;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('members', 'text for WhatsApp not copied', error: e, stackTrace: st);
      return _Said.notCopied;
    }
  });

  /// Asks for the link of the group at this moment and opens it; nothing is copied.
  Future<void> _open() => _during(() async {
    await WhatsappGroupActions(context, ref, widget.sending.workspaceId).join(_group);
    return _said;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // while the screen is filmed the text holds names and words that are nobody's business
    if (ref.watch(recordingPrivacyProvider)) {
      return Padding(padding: AppSpacing.lgAll, child: Text(l10n.whatsappHandoverFilmed, key: const ValueKey('whatsapp-send-filmed')));
    }
    final sending = widget.sending;
    final small = Theme.of(context).textTheme.bodySmall;
    final most = (widget.messages?.newest.length ?? 0).clamp(0, _WhatsappSendSheet.mostMessages);
    final said = switch (_said) {
      null => null,
      _Said.copied => l10n.whatsappSendCopied,
      _Said.notCopied => l10n.whatsappHandoverNotCopied,
      _Said.changed => l10n.whatsappHandoverChanged,
      _Said.notAsked => l10n.whatsappHandoverNotAsked,
    };
    return SingleChildScrollView(
      key: const ValueKey('whatsapp-send-sheet'),
      padding: EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.whatsappSendTitle, style: Theme.of(context).textTheme.titleLarge),
          const FormGap(),
          if (sending.groups.length == 1)
            Text(l10n.whatsappSendTo(sending.groups.first.name))
          else
            AppChoiceChips<String>(
              key: const ValueKey('whatsapp-send-group'),
              choices: [for (final group in sending.groups) AppChoice(value: group.id, label: group.name, key: ValueKey('whatsapp-send-group-${group.id}'))],
              selected: _group,
              onSelected: (id) => setState(() => _group = id),
            ),
          const FormGap(),
          if (widget.texts.length > 1) ...[
            AppChoiceChips<int>(
              key: const ValueKey('whatsapp-send-begin'),
              choices: [for (final (i, text) in widget.texts.indexed) AppChoice(value: i, label: text.label, key: ValueKey('whatsapp-send-begin-$i'))],
              selected: _begun,
              onSelected: _begin,
            ),
            const FormGap(),
          ],
          if (most > 0) ...[
            AppSwitchRow(
              key: const ValueKey('whatsapp-send-messages'),
              title: l10n.whatsappSendMessages,
              value: _count > 0,
              onChanged: _busy ? null : (on) => _take(on ? 1 : 0),
            ),
            if (_count > 0) ...[
              AppChoiceChips<int>(
                key: const ValueKey('whatsapp-send-count'),
                choices: [
                  for (var n = 1; n <= most; n++) AppChoice(value: n, label: l10n.whatsappHandoverCount(n), key: ValueKey('whatsapp-send-count-$n')),
                ],
                selected: _count,
                onSelected: _take,
              ),
              if (_quoted.length < _count) Text(l10n.whatsappHandoverLeftOut(_count - _quoted.length), key: const ValueKey('whatsapp-send-left'), style: small),
            ],
            const FormGap(),
          ],
          AppTextField(
            key: const ValueKey('whatsapp-send-text'),
            controller: _text,
            label: l10n.whatsappHandoverText,
            maxLength: WhatsappHandoverRules.maxText,
            minLines: 4,
            maxLines: 10,
          ),
          if (sending.link.isNotEmpty) Text(l10n.whatsappSendRestricted, key: const ValueKey('whatsapp-send-restricted'), style: small),
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.whatsappHandoverPrivacy, style: small),
          if (said != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Semantics(liveRegion: true, child: Text(said, key: ValueKey('whatsapp-send-said-${_said!.name}'))),
          ],
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            key: const ValueKey('whatsapp-send-copy'),
            onPressed: _busy ? null : _copy,
            icon: const Icon(Icons.copy_outlined),
            label: Text(l10n.whatsappHandoverCopyText),
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            key: const ValueKey('whatsapp-send-open'),
            onPressed: _busy ? null : _open,
            icon: const Icon(Icons.open_in_new),
            label: Text(l10n.whatsappHandoverOpen),
          ),
        ],
      ),
    );
  }
}
