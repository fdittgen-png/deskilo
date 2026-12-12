// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4834 — the guide's Contents by chapter: each chapter folded, the one
// being read open, a guide's title above its chapters. Choosing a heading
// jumps the guide to it.
import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../domain/guide_index.dart';

class GuideContents extends StatelessWidget {
  const GuideContents({
    required this.index,
    required this.current,
    required this.onOpen,
    super.key,
  });

  final GuideIndex index;

  /// The ordinal of the section being read; its chapter is open.
  final int current;

  final ValueChanged<GuideSection> onOpen;

  Widget _tile(BuildContext context, GuideSection s) => ListTile(
    key: ValueKey('help-contents-section-${s.ordinal}'),
    dense: true,
    selected: s.ordinal == current,
    contentPadding: EdgeInsetsDirectional.only(
      start: AppSpacing.md * (s.level - 1),
      end: AppSpacing.md,
    ),
    title: Text(s.title),
    onTap: () => onOpen(s),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView.builder(
      key: const ValueKey('help-contents'),
      itemCount: index.chapters.length,
      itemBuilder: (context, i) {
        final chapter = index.chapters[i];
        final head = index.headingOf(chapter);
        if (head.level == 1) {
          return ListTile(
            key: ValueKey('help-contents-section-${head.ordinal}'),
            title: Text(head.title, style: theme.textTheme.titleMedium),
            onTap: () => onOpen(head),
          );
        }
        if (chapter.end - chapter.first == 1) return _tile(context, head);
        return ExpansionTile(
          key: ValueKey('help-contents-chapter-${head.ordinal}'),
          initiallyExpanded:
              current >= chapter.first && current < chapter.end,
          title: Text(head.title),
          childrenPadding: const EdgeInsetsDirectional.only(
            start: AppSpacing.sm,
          ),
          children: [
            for (var o = chapter.first; o < chapter.end; o++)
              _tile(context, index.sections[o]),
          ],
        );
      },
    );
  }
}
