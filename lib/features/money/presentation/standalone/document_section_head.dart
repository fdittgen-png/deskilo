// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The heading of a part of a document while it is written.
import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';

/// The heading [title] of a part of the document, beside its [icon].
class DocumentSectionHead extends StatelessWidget {
  const DocumentSectionHead({super.key, required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Row(children: [
    Icon(icon, color: Theme.of(context).colorScheme.primary),
    const SizedBox(width: AppSpacing.sm),
    Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.strong)),
  ]);
}
