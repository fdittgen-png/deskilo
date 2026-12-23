// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of one service category, opened from the business's list of them and from every field that picks one.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/service_category_commands.dart';
import '../../domain/service_category.dart';
import '../../providers/service_category_providers.dart';

/// What the refusal of a change says.
String serviceCategoryProblemText(AppLocalizations l10n, ServiceCategoryProblem problem) => switch (problem) {
  ServiceCategoryProblem.nameTaken => l10n.serviceCategoryNameTaken,
  ServiceCategoryProblem.nameRequired => l10n.serviceCategoryNameRequired,
  ServiceCategoryProblem.failed => l10n.serviceCategorySaveFailed,
};

/// Opens the form of [category], or of a new one (null); true when it was saved.
Future<bool> openServiceCategorySheet(BuildContext context, String workspaceId, ServiceCategory? category) {
  final l10n = context.l10n;
  final fields = FormControllers({'categoryName': category?.label ?? ''});
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: category == null ? l10n.serviceCategoryNewTitle : l10n.serviceCategoryEditTitle,
      submitLabel: MaterialLocalizations.of(ref.context).saveButtonLabel,
      submitKey: const ValueKey('service-category-save'),
      onDispose: fields.dispose,
      validate: () => {
        if (fields.text('categoryName').trim().isEmpty) 'categoryName': l10n.serviceCategoryNameRequired,
      },
      onSubmit: () async {
        final problem = await ref.read(serviceCategoryCommandsProvider).save(workspaceId, id: category?.id, label: fields.text('categoryName'));
        ref.invalidate(serviceCategoriesProvider(workspaceId));
        return problem == null ? null : serviceCategoryProblemText(l10n, problem);
      },
      builder: (context, refresh) => [
        AppTextField(
          key: const ValueKey('service-category-name'),
          controller: fields['categoryName'],
          fieldKey: 'categoryName',
          label: l10n.expenseCategoryName,
          helper: l10n.serviceCategoryNameHint,
          autofocus: true,
        ),
      ],
    ),
  );
}

/// Asks for a new category of [workspaceId] and answers it once it is saved and read again; null when none was made.
Future<ServiceCategory?> addServiceCategory(BuildContext context, WidgetRef ref, String workspaceId) async {
  final before = await ref.read(serviceCategoriesProvider(workspaceId).future);
  if (!context.mounted || !await openServiceCategorySheet(context, workspaceId, null) || !context.mounted) return null;
  final known = {for (final c in before) c.id};
  final after = await ref.read(serviceCategoriesProvider(workspaceId).future);
  return after.where((c) => !known.contains(c.id)).firstOrNull;
}
