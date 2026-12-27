// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/links/link_launcher.dart';
import '../../../../core/phone/phone_entry.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_session.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_text_field.dart';
import '../../domain/whatsapp_handover.dart';

/// Shows what goes along to WhatsApp before it goes, and opens the chat with [entry]. Answers whether WhatsApp was opened.
/// [messages] are those of the conversation, the newest first; none for somebody met outside a conversation.
Future<bool> showWhatsappHandoverSheet(
  BuildContext context, {
  required PhoneEntry entry,
  required String who,
  required String about,
  List<WhatsappMessage> messages = const [],
  String link = '',
}) async =>
    await showTask<bool>(
      context,
      size: TaskSize.standard,
      builder: (_) => WhatsappHandoverSheet(entry: entry, who: who, about: about, messages: messages, link: link),
    ) ??
    false;

/// The sheet itself: whom, how many of the last messages, the text to change, and the one sentence about WhatsApp.
@visibleForTesting
class WhatsappHandoverSheet extends ConsumerStatefulWidget {
  const WhatsappHandoverSheet({
    super.key,
    required this.entry,
    required this.who,
    required this.about,
    required this.messages,
    required this.link,
  });

  final PhoneEntry entry;
  final String who;
  final String about;
  final List<WhatsappMessage> messages;
  final String link;

  @override
  ConsumerState<WhatsappHandoverSheet> createState() => _WhatsappHandoverSheetState();
}

class _WhatsappHandoverSheetState extends ConsumerState<WhatsappHandoverSheet> {
  final _text = TextEditingController();
  int _count = 1;
  bool _failed = false;

  /// What the app wrote last, to know what of the field the person wrote.
  String _written = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_written.isEmpty) _write();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Writes the text for the chosen number of messages; words the person added around it stay.
  void _write() {
    final l10n = context.l10n;
    final next = whatsappText(
      about: widget.about,
      quoted: [
        for (final m in whatsappQuotes(widget.messages, _count).taken)
          if (m.mine)
            l10n.whatsappHandoverQuoteMine(m.text)
          else if (widget.who.isEmpty)
            m.text
          else
            l10n.whatsappHandoverQuoteTheirs(widget.who, m.text),
      ],
      link: widget.link,
    );
    _text.text = _written.isNotEmpty && _text.text.contains(_written) ? _text.text.replaceFirst(_written, next) : next;
    _written = next;
  }

  Future<void> _open() async {
    final uri = whatsappLink(widget.entry, text: cutAtWord(_text.text.trim(), WhatsappHandoverRules.maxText));
    final opened = uri != null && await ref.read(linkLauncherProvider)(uri);
    if (!mounted) return;
    if (opened) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _failed = true);
    }
  }

  Future<void> _copy(String text) => Clipboard.setData(ClipboardData(text: text));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final small = Theme.of(context).textTheme.bodySmall;
    final left = whatsappQuotes(widget.messages, _count).left;
    // While the screen is filmed the sheet has names, words and a number that are nobody's business: it shows none of them.
    if (ref.watch(recordingPrivacyProvider)) {
      return Padding(
        key: const ValueKey('whatsapp-handover-sheet'),
        padding: AppSpacing.lgAll,
        child: Text(l10n.whatsappHandoverFilmed, key: const ValueKey('whatsapp-handover-filmed')),
      );
    }
    final number = phoneDisplay(widget.entry);
    final most = widget.messages.where((m) => !m.locked).length.clamp(0, WhatsappHandoverRules.maxQuotes);
    return SingleChildScrollView(
      key: const ValueKey('whatsapp-handover-sheet'),
      padding: EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.whatsappHandoverTitle, style: Theme.of(context).textTheme.titleLarge),
          Text([widget.who, number].where((s) => s.isNotEmpty).join(' · '), key: const ValueKey('whatsapp-handover-to')),
          const SizedBox(height: AppSpacing.md),
          if (most > 0)
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final n in {0, 1, most})
                  ChoiceChip(
                    key: ValueKey('whatsapp-handover-count-$n'),
                    label: Text(l10n.whatsappHandoverCount(n)),
                    selected: _count == n,
                    onSelected: (_) {
                      TaskSession.maybeOf(context)?.markChanged();
                      setState(() {
                        _count = n;
                        _write();
                      });
                    },
                  ),
              ],
            ),
          if (left > 0)
            Text(l10n.whatsappHandoverLeftOut(left), key: const ValueKey('whatsapp-handover-left'), style: small),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            key: const ValueKey('whatsapp-handover-text'),
            controller: _text,
            label: l10n.whatsappHandoverText,
            minLines: 4,
            maxLines: 10,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.whatsappHandoverPrivacy, style: small),
          if (_failed) ...[
            const SizedBox(height: AppSpacing.md),
            Text(l10n.whatsappHandoverNotOpened, key: const ValueKey('whatsapp-handover-failed')),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                TextButton(
                  key: const ValueKey('whatsapp-handover-copy-text'),
                  onPressed: () => _copy(_text.text),
                  child: Text(l10n.whatsappHandoverCopyText),
                ),
                TextButton(
                  key: const ValueKey('whatsapp-handover-copy-number'),
                  onPressed: () => _copy(widget.entry.e164 ?? phoneDisplay(widget.entry)),
                  child: Text(l10n.whatsappHandoverCopyNumber),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            key: const ValueKey('whatsapp-handover-open'),
            onPressed: _open,
            icon: const Icon(Icons.open_in_new),
            label: Text(l10n.whatsappHandoverOpen),
          ),
        ],
      ),
    );
  }
}
