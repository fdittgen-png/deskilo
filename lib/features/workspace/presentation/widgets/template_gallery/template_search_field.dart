// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The template gallery's search: the words typed, and (#1660) the browser of every capability by process for
// whoever does not know the word to type. #4746 -- apart from the gallery's state.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';

class TemplateSearchField extends StatelessWidget {
  const TemplateSearchField({super.key, required this.controller, required this.onQuery, required this.onBrowse});

  final TextEditingController controller;

  /// Every keystroke; the gallery debounces it.
  final ValueChanged<String> onQuery;

  /// Opens the capability browser.
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TextField(
      key: const ValueKey('template-search'),
      controller: controller,
      onChanged: onQuery,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search),
        suffixIcon: IconButton(
          key: const ValueKey('template-browse-capabilities'),
          tooltip: l10n.capabilityBrowserTitle,
          icon: const Icon(Icons.account_tree_outlined),
          onPressed: onBrowse,
        ),
        hintText: l10n.librarySearchHint,
      ),
    );
  }
}
