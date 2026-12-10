// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1659 — what a template search understood (its capabilities), why it could not answer, and a "did you mean" for
// an unknown word. #4746 -- apart from the gallery's state.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../../core/ui/inline_banner.dart';
import '../../../application/template_search.dart';
import '../../capability_labels.dart';

class TemplateSearchStatus extends StatelessWidget {
  const TemplateSearchStatus({super.key, required this.capability, required this.suggestion, required this.onSuggest});

  /// The capability search's answer; null when none ran.
  final TemplateSearchResult? capability;

  /// The nearest known word, offered for an unknown one; null for none.
  final String? suggestion;

  /// The suggestion was taken: search for it.
  final ValueChanged<String> onSuggest;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final capability = this.capability;
    final suggestion = this.suggestion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (capability != null && !capability.unavailable)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              key: const ValueKey('template-search-capabilities'),
              l10n.librarySearchCapabilities(
                  capability.capabilities.map((id) => capabilityLabel(l10n, id)).join(', ')),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (capability != null && capability.unavailable)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: InlineBanner(
              key: const ValueKey('template-search-unavailable'),
              icon: Icons.cloud_off_outlined,
              text: l10n.librarySearchUnavailable,
            ),
          ),
        if (suggestion != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const ValueKey('template-search-suggestion'),
              onPressed: () => onSuggest(suggestion),
              child: Text(l10n.librarySearchSuggestion(suggestion)),
            ),
          ),
      ],
    );
  }
}
