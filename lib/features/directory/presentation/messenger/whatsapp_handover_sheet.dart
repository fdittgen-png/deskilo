// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/links/link_launcher.dart';
import '../../../../core/phone/phone_entry.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_text_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../domain/messenger.dart';

/// Asks the server once more whether WhatsApp may be opened, with which number, and which of the messages with these ids may
/// still go along; null when it could not be asked.
typedef WhatsappFresh = Future<WhatsappHandover?> Function(WidgetRef ref, List<String> messages);

/// What can go along: the first line of the text, what the conversation is about, its messages, the newest first, and the
/// link back to it. Of somebody met outside a conversation there is only the first line.
typedef WhatsappAlong = ({String about, WhatsappSubject? subject, List<WhatsappMessage> messages, String link});

/// Shows what goes along to WhatsApp before it goes, and opens the chat with [entry]. Answers whether the person may have
/// gone on there: WhatsApp was opened, or the text was copied for it.
Future<bool> showWhatsappHandoverSheet(
  BuildContext context, {
  required PhoneEntry entry,
  required String who,
  required WhatsappAlong along,
  required WhatsappFresh fresh,
  required DateTime asked,
}) async {
  var went = false;
  await showTask<void>(
    context,
    size: TaskSize.standard,
    builder: (_) => WhatsappHandoverSheet(
        entry: entry, who: who, along: along, fresh: fresh, asked: asked, onWent: () => went = true),
  );
  return went;
}

/// The sheet itself: whom, how many of the last messages, the text to change, and the one sentence about WhatsApp.
@visibleForTesting
class WhatsappHandoverSheet extends ConsumerStatefulWidget {
  const WhatsappHandoverSheet({
    super.key,
    required this.entry,
    required this.who,
    required this.along,
    required this.fresh,
    required this.asked,
    this.onWent,
  });

  final PhoneEntry entry;
  final String who;
  final WhatsappAlong along;
  final WhatsappFresh fresh;

  /// When the server was asked for what the sheet opens with.
  final DateTime asked;

  /// WhatsApp was opened, as far as anybody can know, or the text was copied for it.
  final VoidCallback? onWent;

  @override
  ConsumerState<WhatsappHandoverSheet> createState() => _WhatsappHandoverSheetState();
}

/// What the sheet has to say about the last tap.
enum _Said {
  nothing,

  /// The system said that nothing opened.
  notOpened,

  /// A browser does not say whether the page opened.
  unsure,

  /// The number, a message or what the conversation is about is not the same any more; nothing was opened.
  changed,

  /// The server confirmed what is on the sheet; a browser opens it with the next tap.
  ready,

  /// The number is not to be seen any more; nothing can be opened.
  gone,

  /// The server could not be asked; nothing was opened.
  notAsked,
  copied,
  notCopied,
}

class _WhatsappHandoverSheetState extends ConsumerState<WhatsappHandoverSheet> {
  final _text = TextEditingController();
  late final _draft = WhatsappDraft(
      about: widget.along.about, subject: widget.along.subject?.words ?? '', link: widget.along.link);
  late PhoneEntry _entry = widget.entry;
  late List<WhatsappMessage> _messages = widget.along.messages;
  late WhatsappSubject? _subject = widget.along.subject;
  int _count = 1;
  bool _context = true;
  bool _asking = false;
  _Said _said = _Said.nothing;

  /// The choice the server confirmed last, as [_choice] names it, and when it was asked; null when nothing on the sheet is
  /// confirmed.
  ({String choice, DateTime asked})? _confirmed;

  /// Counts the questions to the server: only the answer to the last one is used.
  int _question = 0;

  /// Whether the text was written once; the words of the app need the language of the person.
  bool _started = false;

  /// The number and the text of a tap before opened nothing one can be sure of: the text and the number may be copied.
  bool _byHand = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _text.text = _draft.start(_quoted());
    // The sheet opens with what the server has just answered.
    _confirmed = (choice: _choice, asked: widget.asked);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// The messages chosen to go along, the oldest first.
  List<WhatsappMessage> get _taken => _context ? whatsappQuotes(_messages, _count).taken : const [];

  /// The words of the chosen messages with who wrote them, by their id.
  Map<String, String> _quoted() {
    final l10n = context.l10n;
    return {
      for (final m in _taken)
        m.id: m.mine
            ? l10n.whatsappHandoverQuoteMine(m.text)
            : widget.who.isEmpty
                ? m.text
                : l10n.whatsappHandoverQuoteTheirs(widget.who, m.text),
    };
  }

  /// The message the conversation is about, while that goes along.
  WhatsappSubject? get _about => _context ? _subject : null;

  /// Exactly what a confirmation is for: the number, the messages taken along and the one that says what it is about.
  String get _choice => [whatsappLink(_entry), for (final m in _taken) m.id, 'about', _about?.id].join(' ');

  /// Whether the server confirmed exactly the present choice, and lately. A clock that was set back confirms nothing.
  bool get _holds {
    final confirmed = _confirmed;
    if (confirmed == null || confirmed.choice != _choice) return false;
    final age = ref.read(realClockProvider).now().difference(confirmed.asked);
    return !age.isNegative && age <= WhatsappHandoverRules.answerHolds;
  }

  /// Takes another number of messages along.
  void _choose(int count) => _change(() {
        _count = count;
        _text.text = _draft.requote(_text.text, _quoted());
      });

  /// Takes the whole context out of the text, or brings it back.
  void _switch(bool on) => _change(() {
        _context = on;
        _text.text = on ? _draft.withContext(_text.text) : _draft.withoutContext(_text.text);
      });

  /// Makes another choice, which ends what was confirmed and any question under way. A browser has to open the page within
  /// the tap itself, so there the server is asked about the new choice at once.
  void _change(VoidCallback choose) {
    choose();
    _question++;
    _confirmed = null;
    final ahead = !ref.read(linkAnswerKnownProvider);
    _say(_Said.nothing, asking: ahead);
    if (ahead) unawaited(_ask());
  }

  /// Shows what there is to say, and whether the server is being asked.
  void _say(_Said said, {bool asking = false}) => setState(() {
        _said = said;
        _asking = asking;
      });

  /// Whether what is on the sheet may leave it with this tap. The server is asked before; what changed is shown and has to be
  /// looked at first. In a browser a recent answer for exactly this choice counts, and without one the person taps once more.
  Future<bool> _mayGo() async {
    final waits = ref.read(linkAnswerKnownProvider);
    if (!waits && _holds) return true;
    _say(_Said.nothing, asking: true);
    if (!await _ask()) return false;
    if (!waits) _say(_Said.ready);
    return waits;
  }

  /// Asks the server about the present choice and takes over what it answers; whether nothing changed.
  Future<bool> _ask() async {
    final question = ++_question;
    final taken = _taken;
    final about = _about;
    final asked = ref.read(realClockProvider).now();
    final now = await widget.fresh(ref, {for (final m in taken) m.id, ?about?.id}.toList());
    if (!mounted || question != _question) return false;
    final said = switch (now) {
      null => _Said.notAsked,
      WhatsappHandover(:final state) when state != WhatsappState.ready => _Said.gone,
      _ => _take(now, taken, about) ? _Said.changed : _Said.nothing,
    };
    _confirmed = said == _Said.nothing ? (choice: _choice, asked: asked) : null;
    _say(said);
    return said == _Said.nothing;
  }

  /// Takes the number, the words of [taken] and what the conversation is [about] as they are [now] into the sheet; whether
  /// anything is different.
  bool _take(WhatsappHandover now, List<WhatsappMessage> taken, WhatsappSubject? about) {
    final entry = parsePhone(now.number);
    final otherNumber = whatsappLink(entry) != whatsappLink(_entry);
    if (otherNumber) _entry = entry;
    final otherSubject = about != null && whatsappSubjectWords(now.messages[about.id] ?? '') != about.words;
    if (otherSubject) {
      _subject = null;
      _text.text = _draft.withoutSubject(_text.text);
    }
    final others = {
      for (final m in taken)
        if (switch (now.messages[m.id]) { null => null, final words => whatsappBody(words) } case final words when words != m.text)
          m.id: words,
    };
    if (others.isEmpty) return otherNumber || otherSubject;
    _messages = [
      for (final m in _messages)
        if (others.containsKey(m.id))
          (id: m.id, text: others[m.id] ?? '', mine: m.mine, locked: others[m.id] == null)
        else
          m,
    ];
    _text.text = _draft.requote(_text.text, _quoted());
    return true;
  }

  /// Opens WhatsApp with the text of the field.
  Future<void> _open() async {
    if (!await _mayGo()) return;
    final uri = whatsappLink(_entry, text: _text.text.trim());
    final opened = uri != null && await ref.read(linkLauncherProvider)(uri);
    if (opened) widget.onWent?.call();
    if (!mounted) return;
    if (opened && ref.read(linkAnswerKnownProvider)) {
      Navigator.of(context).pop();
    } else {
      _byHand = true;
      _say(opened ? _Said.unsure : _Said.notOpened);
    }
  }

  /// Copies what [text] answers after the server was asked again, and says so only when it is on the clipboard.
  Future<void> _copy(String Function() text) async {
    if (!await _mayGo()) return;
    var said = _Said.copied;
    try {
      await Clipboard.setData(ClipboardData(text: text()));
      widget.onWent?.call();
    } on Object catch (e, st) {
      said = _Said.notCopied;
      // The system may repeat in its error what was to be copied: only the kind of the error is kept.
      TraceLogger.instance.warn('messages', 'copy for whatsapp failed', error: e.runtimeType, stackTrace: st);
    }
    if (mounted) _say(said);
  }

  /// What is said about the last tap, or null.
  String? _words(BuildContext context) {
    final l10n = context.l10n;
    return switch (_said) {
      _Said.nothing => null,
      _Said.notOpened => l10n.whatsappHandoverNotOpened,
      _Said.unsure => l10n.whatsappHandoverUnsure,
      _Said.changed => l10n.whatsappHandoverChanged,
      _Said.ready => l10n.whatsappHandoverReady,
      _Said.gone => l10n.whatsappHandoverGone,
      _Said.notAsked => l10n.whatsappHandoverNotAsked,
      _Said.copied => l10n.kitCopied,
      _Said.notCopied => l10n.whatsappHandoverNotCopied,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final small = Theme.of(context).textTheme.bodySmall;
    // While the screen is filmed the sheet has names, words and a number that are nobody's business: it shows none of them.
    if (ref.watch(recordingPrivacyProvider)) {
      return Padding(
        key: const ValueKey('whatsapp-handover-sheet'),
        padding: AppSpacing.lgAll,
        child: Text(l10n.whatsappHandoverFilmed, key: const ValueKey('whatsapp-handover-filmed')),
      );
    }
    final left = _context ? whatsappQuotes(_messages, _count).left : 0;
    final most = _messages.where((m) => !m.locked && m.text.trim().isNotEmpty).length.clamp(0, WhatsappHandoverRules.maxQuotes);
    final said = _words(context);
    final gone = _said == _Said.gone;
    return SingleChildScrollView(
      key: const ValueKey('whatsapp-handover-sheet'),
      padding: EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.whatsappHandoverTitle, style: Theme.of(context).textTheme.titleLarge),
          Text([widget.who, if (!gone) phoneDisplay(_entry)].where((s) => s.isNotEmpty).join(' · '),
              key: const ValueKey('whatsapp-handover-to')),
          const SizedBox(height: AppSpacing.md),
          AppSwitchRow(
            key: const ValueKey('whatsapp-handover-context'),
            title: l10n.whatsappHandoverContext,
            value: _context,
            onChanged: _switch,
          ),
          if (_context && most > 0)
            AppChoiceChips<int>(
              key: const ValueKey('whatsapp-handover-count'),
              choices: [
                for (final n in {0, 1, most})
                  AppChoice(value: n, label: l10n.whatsappHandoverCount(n), key: ValueKey('whatsapp-handover-count-$n')),
              ],
              selected: _count,
              onSelected: _choose,
            ),
          if (left > 0)
            Text(l10n.whatsappHandoverLeftOut(left), key: const ValueKey('whatsapp-handover-left'), style: small),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            key: const ValueKey('whatsapp-handover-text'),
            controller: _text,
            label: l10n.whatsappHandoverText,
            maxLength: WhatsappHandoverRules.maxText,
            minLines: 4,
            maxLines: 10,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.whatsappHandoverPrivacy, style: small),
          if (said != null) ...[
            const SizedBox(height: AppSpacing.md),
            Semantics(liveRegion: true, child: Text(said, key: ValueKey('whatsapp-handover-said-${_said.name}'))),
          ],
          if (_byHand && !gone)
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                TextButton(
                  key: const ValueKey('whatsapp-handover-copy-text'),
                  onPressed: _asking ? null : () => _copy(() => _text.text.trim()),
                  child: Text(l10n.whatsappHandoverCopyText),
                ),
                TextButton(
                  key: const ValueKey('whatsapp-handover-copy-number'),
                  onPressed: _asking ? null : () => _copy(() => _entry.e164 ?? phoneDisplay(_entry)),
                  child: Text(l10n.whatsappHandoverCopyNumber),
                ),
              ],
            ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            key: const ValueKey('whatsapp-handover-open'),
            onPressed: _asking || gone ? null : _open,
            icon: const Icon(Icons.open_in_new),
            label: Text(l10n.whatsappHandoverOpen),
          ),
        ],
      ),
    );
  }
}
