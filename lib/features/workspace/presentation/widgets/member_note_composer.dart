// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/kit/composer_field.dart';
import '../../../../core/ui/kit/filled_sign_button.dart';
import '../../../../core/ui/kit/progress_mark.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/member_note.dart';
import '../../domain/member_note_refs.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/recorded_note_words.dart';
import '../../providers/workspace_providers.dart';
import 'composer_attach_menu.dart';
import 'member_note_composer/composer_reference_pickers.dart';
import 'member_note_composer/composer_text_rules.dart';
import 'note_record_open.dart';

/// The ONE message composer (#523/refactor): text field, the two
/// reference chips (any participant's reservation/check-in, any
/// space) and the send button. The conversation thread and the
/// broadcast dialog embed the same widget, so composing works — and
/// evolves — identically everywhere.
class MemberNoteComposer extends ConsumerStatefulWidget {
  const MemberNoteComposer({
    super.key,
    required this.onSend,
    this.autofocus = true,
    this.seedBody,
    this.quoted,
    this.onCancelQuote,
    this.onChanged,
    this.compact = false,
    this.referencesAllowed = true,
    this.referencesHint,
    this.mentionCandidates = const [],
    this.mentionTokens = false,
  });

  /// People who can be `@mentioned`: a member id in a workspace group,
  /// an account id in a cross-workspace group.
  final List<({String id, String name})> mentionCandidates;

  /// #2216 — a pick writes `[at:id|name]`, checked and notified; else `@name`.
  final bool mentionTokens;

  /// #821 — every keystroke, for the draft store.
  final ValueChanged<String>? onChanged;

  /// #821 — the two reference chips folded into ONE attach menu beside
  /// the field, a counter as the limit nears, a spinner while sending.
  final bool compact;

  /// Whether this conversation may carry references (0381): only when every
  /// person in it belongs to the workspace the reference points at. When
  /// false the attach controls are replaced by [referencesHint].
  final bool referencesAllowed;
  final String? referencesHint;

  /// Called with the trimmed body; returns true when it went out (the
  /// field then clears).
  final Future<bool> Function(String body) onSend;
  final bool autofocus;

  /// #622 — pre-seeded body (e.g. a `[res:…]` reference to the booking
  /// the conversation is about); the caret lands after it so the
  /// member just types around the reference.
  final String? seedBody;

  /// #798 — the message being replied to, shown above the field.
  ///
  /// Composer STATE rather than text in the field: the token is built at
  /// send time, so a quote cannot be half-deleted by a stray backspace
  /// into something that no longer parses.
  final ({String id, String preview})? quoted;
  final VoidCallback? onCancelQuote;

  @override
  ConsumerState<MemberNoteComposer> createState() =>
      _MemberNoteComposerState();
}

class _MemberNoteComposerState extends ConsumerState<MemberNoteComposer> with ComposerReferencePickers {
  final _body = TextEditingController();
  bool _sending = false;

  /// What is stored for a token whose label the page invents while the app is being filmed.
  final Map<String, String> _sentTokens = {};

  /// The people who can be mentioned, as the page shows them and as a message stores them. Null until they are read, and
  /// read only while the app is being filmed.
  List<MentionPerson>? _people;

  /// [text] as it is stored: every reference and every mention with its true name.
  String _asSent(String text) {
    if (_sentTokens.isEmpty) return text;
    // the longest first and all at once: neither a shorter name nor a true one just put back is taken for another
    final shown = _sentTokens.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
    return text.replaceAllMapped(RegExp(shown.map(RegExp.escape).join('|')), (match) => _sentTokens[match.group(0)]!);
  }

  /// How close to the limit the counter appears (#821).
  static const int _counterFrom = 100;

  @override
  void initState() {
    super.initState();
    // recording switched while a message is written: the field follows, and what is sent stays the true text
    ref.listenManual(noteWordsShownProvider, (_, words) {
      _people = null;
      _write(_asSent(_body.text), words: words);
      unawaited(_readPeople());
    });
    final seed = widget.seedBody;
    if (seed != null && seed.trim().isNotEmpty) {
      _write(seed, words: ref.read(noteWordsShownProvider));
    }
    unawaited(_readPeople());
  }

  @override
  void didUpdateWidget(MemberNoteComposer old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.mentionCandidates, widget.mentionCandidates)) unawaited(_readPeople());
  }

  /// Reads who can be mentioned while the app is being filmed, and writes the field again when it mentions somebody.
  Future<void> _readPeople() async {
    if (ref.read(noteWordsShownProvider) == null) return;
    final candidates = widget.mentionCandidates;
    final people = await mentionPeople();
    final words = mounted ? ref.read(noteWordsShownProvider) : null;
    // switched off, or other people since: that read writes the field
    if (words == null || !listEquals(candidates, widget.mentionCandidates)) return;
    _people = people;
    final stored = _asSent(_body.text);
    if (stored.contains('@')) _write(stored, words: words);
  }

  /// The words shown of the message [id] answered with this one. They are sent as they are; while the app is being
  /// filmed the page leaves them out.
  String _shownQuote(String id, String preview) =>
      (ref.watch(noteWordsShownProvider) ?? storedNoteWords)(NoteQuoteRef(id: id, preview: preview));

  /// Writes [stored] into the field in [words], the stored ones when null, and keeps what each token stands for.
  void _write(String stored, {required NoteWords? words}) {
    var text = stored;
    _sentTokens.clear();
    if (words != null) {
      final tokens = noteTokensIn(stored, words);
      final people = _people;
      // one true name missing: that person could not be found in the text, so it stays masked as before the read
      final known = people != null && people.every((person) => person.stored != null);
      final mentions = recordedMentionsIn(
        tokens.text,
        known ? {for (final person in people.reversed) ?person.stored: person.name} : null,
      );
      _sentTokens
        ..addAll(tokens.stored)
        ..addAll(mentions.stored);
      text = mentions.text;
    }
    if (text == _body.text) return; // the caret stays where it is
    _body.text = text;
    _body.selection = TextSelection.collapsed(offset: text.length);
  }

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  /// The send button, or a spinner while the message goes out.
  Widget _sendControl(AppLocalizations l10n) => _sending
      ? const Padding(
          padding: EdgeInsets.all(AppSpacing.sm),
          child: ProgressMark(),
        )
      : FilledSignButton(
          key: const ValueKey('member-note-send'),
          icon: Icons.send,
          tooltip: l10n.memberNoteSend,
          onPressed: _send,
        );

  /// Inserts [token] at the caret (or the end), padded with spaces so
  /// the link never glues to a word.
  @override
  void insertToken(String token, {String? sent}) {
    if (sent != null && sent != token) _sentTokens[token] = sent;
    final selection = _body.selection;
    final next = textWithToken(_body.text,
        start: selection.isValid ? selection.start : null, end: selection.isValid ? selection.end : null, token: token);
    _body.text = next.text;
    _body.selection = TextSelection.collapsed(offset: next.caret);
    setState(() {});
  }

  /// #842 — the reference kinds this workspace offers. A refund opens
  /// as the credit note it is, so it needs no entry of its own.
  List<NoteRecordKind> get _recordKinds =>
      ref.read(enabledFeaturesSyncProvider)
              .contains(WorkspaceFeature.richMessageRefs)
          ? const [
              NoteRecordKind.alert,
              NoteRecordKind.validation,
              NoteRecordKind.invoice,
              NoteRecordKind.payment,
            ]
          : const [];

  String _recordLabel(AppLocalizations l10n, NoteRecordKind kind) =>
      switch (kind) {
        NoteRecordKind.alert => l10n.noteRefAlert,
        NoteRecordKind.validation => l10n.noteRefValidation,
        NoteRecordKind.invoice => l10n.invoicePdfTitle,
        NoteRecordKind.payment => l10n.eventTypePayment,
        NoteRecordKind.refund => l10n.eventTypeRefund,
      };

  Future<void> _send() async {
    final typed = _asSent(_body.text.trim());
    if (typed.isEmpty || _sending) return;
    final quoted = widget.quoted;
    // The quote leads the body: the bubble splits it back off and
    // renders it as the block above the reply.
    final body = quoted == null
        ? typed
        : '${quoteToken(quoted.id, quoted.preview)}\n$typed';
    setState(() => _sending = true);
    final sent = await widget.onSend(body);
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (sent) _body.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final quoted = widget.quoted;
    final attach = ComposerAttachMenu(
      kinds: _recordKinds,
      labelOf: (kind) => _recordLabel(l10n, kind),
      withMention: widget.mentionCandidates.isNotEmpty,
      onReservation: pickReservation,
      onSpace: pickSpace,
      onMention: pickMention,
      onRecord: pickRecord,
    );
    // #4060 — at desk width the attach menu, the field and send are one row.
    final oneRow =
        widget.referencesAllowed &&
        WindowClass.of(context).atLeast(WindowClass.expanded);
    final field = AppComposerField(
          key: const ValueKey('member-note-body'),
          controller: _body,
          onSend: _send,
          autofocus: widget.autofocus,
          maxLength: MemberNoteRules.maxLength,
          onChanged: (text) {
            widget.onChanged?.call(_asSent(text)); // a draft is stored too
            if (widget.compact) setState(() {});
          },
          label: l10n.memberNoteHint,
          // #821 — silent until the limit is near, then it says how
          // much room is left instead of just stopping the keys.
          counter: counterShown(compact: widget.compact,
                  left: MemberNoteRules.maxLength - _body.text.length, from: _counterFrom)
              ? (l10n.composerCharsLeft(
                      MemberNoteRules.maxLength - _body.text.length))
              : '',
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (quoted != null)
          Container(
            key: const ValueKey('composer-quote'),
            margin: const EdgeInsets.only(bottom: AppSpacing.xs),
            padding: const EdgeInsets.only(left: AppSpacing.sm, top: AppSpacing.xs, bottom: AppSpacing.xs),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: AppRadius.smAll,
              border: Border(
                left: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 3,
                ),
              ),
            ),
            child: Row(children: [
              Expanded(
                child: Text(
                  _shownQuote(quoted.id, quoted.preview),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontStyle: FontStyle.italic,
                      ),
                ),
              ),
              IconButton(
                key: const ValueKey('composer-quote-cancel'),
                icon: const Icon(Icons.close, size: 18),
                tooltip: l10n.commonCancel,
                onPressed: widget.onCancelQuote,
              ),
            ]),
          ),
        if (!oneRow) field,
        if (!widget.referencesAllowed)
          Row(children: [
            if (widget.mentionCandidates.isNotEmpty)
              IconButton(
                key: const ValueKey('member-note-mention'),
                tooltip: l10n.composerMention,
                onPressed: pickMention,
                icon: const Icon(Icons.alternate_email),
              ),
            Tooltip(
              message: widget.referencesHint ?? '',
              child: IconButton(
                key: const ValueKey('composer-attach-locked'),
                tooltip: widget.referencesHint,
                onPressed: null,
                icon: const Icon(Icons.link_off),
              ),
            ),
            Expanded(
              child: Text(
                widget.referencesHint ?? '',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            _sendControl(l10n),
          ])
        else if (oneRow)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            attach,
            Expanded(child: field),
            _sendControl(l10n),
          ])
        else if (widget.compact)
          Row(children: [
            attach,
            const Spacer(),
            _sendControl(l10n),
          ])
        else
        // #523 — attach references: they read as links on the other
        // side and open the reservation / the space's booking sheet.
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                children: [
                  ActionChip(
                    key: const ValueKey('member-note-ref-reservation'),
                    avatar:
                        const Icon(Icons.event_available_outlined, size: 18),
                    label: Text(
                        l10n.noteRefReservation),
                    onPressed: pickReservation,
                  ),
                  ActionChip(
                    key: const ValueKey('member-note-ref-space'),
                    avatar: const Icon(Icons.chair_outlined, size: 18),
                    label: Text(l10n.noteRefSpace),
                    onPressed: pickSpace,
                  ),
                  for (final kind in _recordKinds)
                    ActionChip(
                      key: ValueKey('member-note-ref-${kind.name}'),
                      avatar: Icon(noteRecordIcon(kind), size: 18),
                      label: Text(_recordLabel(l10n, kind)),
                      onPressed: () => pickRecord(kind),
                    ),
                ],
              ),
            ),
            FilledSignButton(
              key: const ValueKey('member-note-send'),
              icon: Icons.send,
              tooltip: l10n.memberNoteSend,
              onPressed: _sending ? null : _send,
            ),
          ],
        ),
      ],
    );
  }
}
