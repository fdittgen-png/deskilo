// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One message, as every conversation of DesKilo draws it. It is an entry of the calendar: a tinted ground with a band along
// its edge. What others wrote stands at the start of the line with the band before it, in the colour of its business where
// the page knows one; the reader's own stands at the end, with the band behind it in the colour of the app. One widget, so
// that a group's messages, a direct one's and an inquiry's cannot drift apart.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:schedule_board/schedule_board.dart' show TileShape;

import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/page_measures.dart';

class MessageTile extends StatelessWidget {
  const MessageTile({
    super.key,
    required this.mine,
    required this.widest,
    required this.words,
    required this.time,
    this.color,
    this.follows = false,
    this.author,
    this.before = const [],
    this.after = const [],
    this.signs = const [],
    this.receipt,
  });

  final bool mine;

  /// The room its line gives it ([widestIn]).
  final double widest;

  /// What was written.
  final Widget words;
  final String time;

  /// The colour of the business it was written in; none between people.
  final Color? color;

  /// Whether it follows another message of the same person, whose name and distance it then does without.
  final bool follows;

  /// Who wrote it, where that is not said by the conversation itself.
  final String? author;

  /// Over the words: the message it answers, where it was forwarded from.
  final List<Widget> before;

  /// Under the words: what others answered with a sign.
  final List<Widget> after;

  /// Beside the time: locked, starred, edited.
  final List<Widget> signs;

  /// Whether one of the reader's own arrived and was read.
  final Widget? receipt;

  /// The share of its line a message takes at most, never past the measure a line is read in.
  static double widestIn(double room) => min(room * 0.8, kReadingColumnWidth);

  /// The ink of what is said beside the words.
  static Color quietOf(BuildContext context) => Theme.of(context).colorScheme.onSurfaceVariant;

  /// As tall as the button that comes beside it, so that nothing moves when it does.
  static const double _least = 40;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme, quiet = quietOf(context), author = this.author;
    return Padding(
      padding: EdgeInsets.only(top: follows ? AppSpacing.xxs : AppSpacing.sm),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widest, minHeight: _least),
        child: TileShape(
          color: mine ? scheme.primary : color ?? scheme.outline,
          bandAtEnd: mine,
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              start: mine ? AppSpacing.md : AppSpacing.lg,
              top: AppSpacing.sm,
              end: mine ? AppSpacing.lg : AppSpacing.md,
              bottom: AppSpacing.sm,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (author != null && !follows)
                  Text(author, style: theme.textTheme.labelMedium?.copyWith(color: quiet)),
                ...before,
                // a short message has its time beside it, a longer one under its last line
                Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.xxs,
                  children: [
                    words,
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: AppSpacing.xs,
                      children: [
                        ...signs,
                        Text(time, style: theme.textTheme.labelSmall?.copyWith(color: quiet)),
                        ?receipt,
                      ],
                    ),
                  ],
                ),
                ...after,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A sign beside the time of a message: that it is locked, or starred by the reader.
class MessageSign extends StatelessWidget {
  const MessageSign(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) => Icon(icon, size: 12, color: MessageTile.quietOf(context));
}

/// The word beside the time of a message that was changed after it was sent.
class MessageEdited extends StatelessWidget {
  const MessageEdited(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: MessageTile.quietOf(context)));
}

/// How long after a message another one of the same person still belongs to it.
const Duration _breath = Duration(minutes: 5);

/// Whether what [author] wrote at [at] follows a message of the same person, written by [before] at [beforeAt].
bool followsMessage({
  required String author,
  required DateTime at,
  required String before,
  required DateTime beforeAt,
}) => author == before && at.difference(beforeAt) < _breath;
