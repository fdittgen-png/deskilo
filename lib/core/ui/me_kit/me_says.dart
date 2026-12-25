// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a page of Me says between its things: the day they belong to, what a person has to know before they read on, and
// that there is nothing here.
import 'package:flutter/material.dart';
import 'package:schedule_board/schedule_board.dart' show TileShape, WordsAndButton;

import 'me_tokens.dart';

/// The heading over the things of one day, or of one kind; [now] for today's.
class MeHeading extends StatelessWidget {
  const MeHeading(this.text, {super.key, this.now = false, this.hue, this.words, this.end});

  final String text;
  final bool now;

  /// The colour of the business whose things stand under it.
  final Color? hue;

  /// Drawn in place of [text] where the words carry a mark of their own.
  final Widget? words;

  /// At the end of its line: how many there are, the way to all of them. Under the words where both have no room beside each
  /// other.
  final Widget? end;

  /// The room a heading's words keep beside what stands at the end of them.
  static const double _words = 96;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(MeSpace.s4, MeSpace.s4, MeSpace.s4, MeSpace.s1),
      child: WordsAndButton(
        least: _words,
        words: Row(
          children: [
            if (hue case final hue?) ...[
              Icon(Icons.circle, size: MeSpace.s3, color: hue),
              const SizedBox(width: MeSpace.s2),
            ],
            Expanded(
              child: Semantics(
                header: true,
                child: DefaultTextStyle.merge(
                  style: Theme.of(context).textTheme.labelLarge?.meSelected.copyWith(
                    color: now ? t.accent : t.secondaryText,
                  ),
                  child: words ?? Text(text),
                ),
              ),
            ),
          ],
        ),
        button: end,
      ),
    );
  }
}

/// What stands under a heading that puts it away and brings it back, for a list that is long because one business has many.
class MeFold extends StatefulWidget {
  const MeFold(this.text, {super.key, this.hue, this.words, required this.child});

  final String text;
  final Color? hue;
  final Widget? words;
  final Widget child;

  @override
  State<MeFold> createState() => _MeFoldState();
}

class _MeFoldState extends State<MeFold> {
  bool _open = true;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        button: true,
        expanded: _open,
        child: InkWell(
          borderRadius: MeRadius.entryAll,
          onTap: () => setState(() => _open = !_open),
          child: MeHeading(
            widget.text,
            hue: widget.hue,
            words: widget.words,
            end: Icon(
              _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              size: MeSpace.s5,
              color: MeTokens.of(context).secondaryText,
            ),
          ),
        ),
      ),
      if (_open) widget.child,
    ],
  );
}

/// One thing said in a line after the sign of what it is about: an address, the hours, who may read it.
class MeSignLine extends StatelessWidget {
  const MeSignLine(this.sign, {super.key, this.said, required this.child});

  final IconData sign;

  /// What the sign stands for, for whoever does not see it.
  final String? said;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    // as tall as a line of the words, so that the sign stands in the middle of the first of them
    final line = MediaQuery.textScalerOf(context).scale(style.fontSize ?? MeSpace.s4) * (style.height ?? 1);
    return Padding(
      padding: const EdgeInsets.only(top: MeSpace.hair),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: line,
            child: Icon(sign, size: MeSpace.s4, semanticLabel: said, color: MeTokens.of(context).secondaryText),
          ),
          const SizedBox(width: MeSpace.s1),
          Flexible(child: child),
        ],
      ),
    );
  }
}

/// Something a person has to know before they read on, over the things it is about: which business did not answer, that a
/// message may not have arrived. It is said in [text], what can be done about it on its button, both by whoever knows them.
class MeNotice extends StatelessWidget {
  const MeNotice({
    super.key,
    required this.text,
    this.icon = Icons.cloud_off_outlined,
    this.color,
    this.action,
    this.actionKey,
    this.onAction,
  });

  final String text;
  final IconData icon;

  /// The colour along its edge; that of a warning where none is given.
  final Color? color;
  final String? action;
  final Key? actionKey;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context), color = this.color ?? t.states.warning, action = this.action;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MeSpace.s2, vertical: MeSpace.s1),
        child: TileShape(
          color: color,
          child: WordsAndButton(
            words: Padding(
              padding: const EdgeInsets.fromLTRB(MeSpace.s4, MeSpace.s2, MeSpace.s2, MeSpace.s2),
              child: Row(
                children: [
                  Icon(icon, size: MeSpace.s5, color: color),
                  const SizedBox(width: MeSpace.s3),
                  Expanded(
                    child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: t.text)),
                  ),
                ],
              ),
            ),
            button: action == null
                ? null
                : Padding(
                    padding: const EdgeInsetsDirectional.only(end: MeSpace.s2),
                    child: TextButton(
                      key: actionKey,
                      style: TextButton.styleFrom(foregroundColor: t.text),
                      onPressed: onAction,
                      child: Text(action),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// That there is nothing here, and the one thing that can be done about it.
class MeNothing extends StatelessWidget {
  const MeNothing({super.key, required this.text, required this.icon, this.hint, this.button});

  final String text;
  final IconData icon;
  final String? hint;
  final Widget? button;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context), text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(MeSpace.s6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: MeSpace.s14,
              height: MeSpace.s14,
              decoration: BoxDecoration(color: t.accentTint, shape: BoxShape.circle),
              child: Icon(icon, color: t.accent),
            ),
            const SizedBox(height: MeSpace.s4),
            Text(this.text, textAlign: TextAlign.center, style: text.bodyLarge?.copyWith(color: t.text)),
            if (hint case final hint?) ...[
              const SizedBox(height: MeSpace.s1),
              Text(hint, textAlign: TextAlign.center, style: text.bodySmall?.copyWith(color: t.secondaryText)),
            ],
            if (button case final button?) ...[const SizedBox(height: MeSpace.s4), button],
          ],
        ),
      ),
    );
  }
}
