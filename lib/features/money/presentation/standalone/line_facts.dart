// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The facts of one line of a quotation or an order, as the server gave them: where the line comes from, and later its
// dates and the source of its price. One trailing area of the line row shows them all, so a new fact is an entry of
// the list a screen gives, never a new layout. Nothing here works a fact out.
import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';

/// One fact about a line: its words, the icon beside them and the key a test finds it by, with the [explanation] a tap
/// shows; null for a fact that says it all.
@immutable
class LineFact {
  const LineFact({required this.key, required this.icon, required this.text, this.explanation});

  final String key;
  final IconData icon;
  final String text;
  final String? explanation;
}

/// The facts a screen gives for one line form; none for a line it knows nothing about.
typedef LineFactsOf<T> = List<LineFact> Function(T line);

/// The facts of one line, side by side, wrapping on a narrow screen; nothing at all when there are none.
class LineFactsArea extends StatelessWidget {
  const LineFactsArea({super.key, required this.facts});

  final List<LineFact> facts;

  @override
  Widget build(BuildContext context) {
    if (facts.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final f in facts)
          if (f.explanation case final why?)
            _ExplainedFact(key: ValueKey(f.key), fact: f, explanation: why)
          else
            _FactWords(key: ValueKey(f.key), fact: f),
      ],
    );
  }
}

/// The words of a fact beside its icon.
class _FactWords extends StatelessWidget {
  const _FactWords({super.key, required this.fact});

  final LineFact fact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // the icon only marks the kind of fact: the words say it, so a screen reader reads the words alone
        ExcludeSemantics(
          child: Icon(
            fact.icon,
            size: quiet?.fontSize,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Flexible(child: Text(fact.text, style: quiet)),
      ],
    );
  }
}

/// A fact that explains itself: a tap, or the keyboard, shows its [explanation] beside it for a while.
class _ExplainedFact extends StatefulWidget {
  const _ExplainedFact({super.key, required this.fact, required this.explanation});

  final LineFact fact;
  final String explanation;

  @override
  State<_ExplainedFact> createState() => _ExplainedFactState();
}

class _ExplainedFactState extends State<_ExplainedFact> {
  /// How long the explanation stays open: time to read its few sentences.
  static const _readingTime = Duration(seconds: 10);

  final _bubble = GlobalKey<TooltipState>();

  @override
  Widget build(BuildContext context) => Tooltip(
    key: _bubble,
    message: widget.explanation,
    // shown by the button below, which the keyboard and a screen reader reach too
    triggerMode: TooltipTriggerMode.manual,
    showDuration: _readingTime,
    child: Semantics(
      button: true,
      child: InkWell(
        key: ValueKey('${widget.fact.key}-why'),
        onTap: () => _bubble.currentState?.ensureTooltipVisible(),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            heightFactor: 1,
            child: _FactWords(fact: widget.fact),
          ),
        ),
      ),
    ),
  );
}
