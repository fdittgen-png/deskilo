// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The template gallery's tags, one chip each, in a row that scrolls with faded edges. #4746 -- apart from the
// gallery's state.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../../core/ui/edge_fade_scroll.dart';
import '../../template_words.dart';

class TemplateTagRow extends StatelessWidget {
  const TemplateTagRow({super.key, required this.tags, required this.chosen, required this.onToggle});

  final List<String> tags;
  final Set<String> chosen;
  final void Function(String tag, {required bool on}) onToggle;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: AppSpacing.sm),
          EdgeFadeScroll(
            child: Row(children: [
              for (final tag in tags)
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: FilterChip(
                    key: ValueKey('template-tag-$tag'),
                    label: Text(templateTagName(context.l10n, tag)),
                    selected: chosen.contains(tag),
                    onSelected: (on) => onToggle(tag, on: on),
                  ),
                ),
            ]),
          ),
        ],
      );
}
