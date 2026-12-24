// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a page of Me says between its things: the day they belong to, what a person has to know before they read on, and
// that there is nothing here.
import 'package:flutter/material.dart';
import 'package:schedule_board/schedule_board.dart' show TileShape, WordsAndButton;

import 'me_tokens.dart';

/// The heading over the things of one day, or of one kind; [now] for today's.
class MeHeading extends StatelessWidget {
  const MeHeading(this.text, {super.key, this.now = false, this.end});

  final String text;
  final bool now;

  /// At the end of its line: how many there are, the way to all of them.
  final Widget? end;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(MeSpace.s4, MeSpace.s4, MeSpace.s4, MeSpace.s1),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                text,
                style: Theme.of(context).textTheme.labelLarge?.meSelected.copyWith(color: now ? t.accent : t.secondaryText),
              ),
            ),
          ),
          ?end,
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
