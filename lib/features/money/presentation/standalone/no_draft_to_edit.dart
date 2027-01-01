// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5837 -- what the editor of an order or a quote shows when there is no draft to edit: nothing empty to fill in, and the
// way to the document's own page.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/empty_state.dart';

class NoDraftToEdit extends StatelessWidget {
  const NoDraftToEdit({
    super.key,
    required this.says,
    required this.keyPrefix,
    required this.openLabel,
    required this.address,
  });

  /// That there is no draft, for this kind of document.
  final String says;

  /// `order` or `quote`.
  final String keyPrefix;
  final String openLabel;

  /// The page of the document.
  final String address;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      children: [
        EmptyState(icon: Icons.edit_off_outlined, title: says),
        FilledButton.tonal(
          key: ValueKey('$keyPrefix-no-draft-open'),
          onPressed: () => context.go(address),
          child: Text(openLabel),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
    ),
  );
}
