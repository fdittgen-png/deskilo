// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../reservations/domain/space_code.dart';
import '../../../reservations/presentation/widgets/reference_open.dart';
import '../../domain/member_note_refs.dart';
import '../../providers/recorded_note_words.dart';
import 'note_record_open.dart';

/// Renders a member note's FULL body (#523): plain text — emojis are
/// just text and render as such — with the `[res:…]` / `[space:…]`
/// reference tokens shown as tappable links. Tapping a reservation
/// link opens that reservation's detail sheet; tapping a space link
/// opens the space's booking sheet, ready to discuss (and book) a
/// future reservation of the seat, table, room or level.
class MemberNoteBody extends ConsumerWidget {
  const MemberNoteBody({
    super.key,
    required this.body,
    this.style,
    this.linkColor,
    this.mentions = const {},
    this.selfIds = const {},
  });

  /// Names mentioned as `@Name` in a group: shown in bold.
  final Set<String> mentions;

  /// #2216 — my own ids (member and account): a mention of me stands out.
  final Set<String> selfIds;

  final String body;
  final TextStyle? style;

  /// Link color override — a bubble on `primaryContainer` must carry
  /// its on-color, not the theme primary (contrast, field report).
  /// Bold + underline keep the links distinguishable either way.
  final Color? linkColor;

  IconData _spaceIcon(SpaceKind kind) => switch (kind) {
        SpaceKind.seat => Icons.chair_outlined,
        SpaceKind.desk => Icons.table_restaurant_outlined,
        SpaceKind.office => Icons.meeting_room_outlined,
        SpaceKind.level => Icons.layers_outlined,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final base = style ?? theme.textTheme.bodyMedium;
    final words = ref.watch(noteWordsShownProvider) ?? storedNoteWords;
    final linkInk = linkColor ?? theme.colorScheme.primary;
    final linkStyle = base?.copyWith(
      color: linkInk,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
      decorationColor: linkInk,
    );

    // Each link is a REAL widget (field report): TextSpan tap
    // recognizers are hit-tested by character position, which the
    // WidgetSpan icons distort — taps landed on nothing. An InkWell
    // hit-tests like any widget and gives touch feedback for free.
    InlineSpan link({
      required Key key,
      required IconData icon,
      required String label,
      required VoidCallback onTap,
    }) =>
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: InkWell(
            key: key,
            onTap: onTap,
            borderRadius: AppRadius.smAll,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xxs),
                  child: Icon(icon,
                      size: 15, color: theme.colorScheme.primary),
                ),
                // a name longer than the line goes on below, beside a narrow list too
                Flexible(child: Text(label, style: linkStyle)),
              ],
            ),
          ),
        );

    return Text.rich(
      TextSpan(children: [
        for (final segment in parseNoteBody(body))
          switch (segment) {
            NoteText() => _mentioned(words(segment), base),
            NoteReservationRef(:final id) => link(
                key: ValueKey('member-note-reservation-$id'),
                icon: Icons.event_available_outlined,
                label: words(segment),
                onTap: () => openReservationById(context, ref, id),
              ),
            NoteSpaceRef(:final kind, :final id, :final label) => link(
                key: ValueKey('member-note-space-${kind.name}-$id'),
                icon: _spaceIcon(kind),
                label: label,
                onTap: () =>
                    openSpaceById(context, ref, kind: kind, id: id),
              ),
            // #842 — an alert, a validation trail, or the financial
            // document the message is about.
            NoteRecordRef(:final kind, :final id) => link(
                key: ValueKey('member-note-record-${kind.name}-$id'),
                icon: noteRecordIcon(kind),
                label: words(segment),
                onTap: () =>
                    openRecordById(context, ref, kind: kind, id: id),
              ),
            // #798 — a LEADING quote is rendered as a block by the
            // bubble and never reaches here. One left mid-sentence
            // still has to read as something: the words it quotes.
            NoteQuoteRef() =>
              TextSpan(text: '«${words(segment)}»', style: base),
            // #2216 — a mention reads as the name; a mention of me is
            // tinted like a highlighter, so I find it in a long thread.
            NoteMention(:final id) => TextSpan(
                text: '@${words(segment)}',
                style: selfIds.contains(id)
                    ? base?.strong.copyWith(
                        backgroundColor: theme.colorScheme.tertiaryContainer,
                        color: theme.colorScheme.onTertiaryContainer,
                      )
                    : base?.strong,
              ),
          },
      ]),
    );
  }

  /// Plain text with `@Name` of a group member in bold (0383).
  TextSpan _mentioned(String text, TextStyle? base) {
    if (mentions.isEmpty || !text.contains('@')) {
      return TextSpan(text: text, style: base);
    }
    final names = mentions.toList()..sort((a, b) => b.length.compareTo(a.length));
    final pattern = RegExp(
      '@(?:${names.map(RegExp.escape).join('|')})',
      caseSensitive: false,
    );
    final spans = <InlineSpan>[];
    var at = 0;
    for (final m in pattern.allMatches(text)) {
      if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start), style: base));
      spans.add(TextSpan(
        text: m.group(0),
        style: base?.strong,
      ));
      at = m.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at), style: base));
    return TextSpan(children: spans);
  }
}
