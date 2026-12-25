// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of one service category, opened from the business's list of them and from every field that picks one: its name
// and, while the business gives sessions, what makes it an activity.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/service_category_commands.dart';
import '../../domain/service_category.dart';
import '../../providers/service_activity_provider.dart';
import '../../providers/service_category_providers.dart';
import 'service_activity_draft.dart';
import 'service_activity_fields.dart';

/// What the refusal of a change says.
String serviceCategoryProblemText(AppLocalizations l10n, ServiceCategoryProblem problem) => switch (problem) {
  ServiceCategoryProblem.nameTaken => l10n.serviceCategoryNameTaken,
  ServiceCategoryProblem.nameRequired => l10n.serviceCategoryNameRequired,
  ServiceCategoryProblem.variantUnknown => l10n.serviceActivityVariantRefused,
  ServiceCategoryProblem.wordsMalformed => l10n.serviceActivityWordsRefused,
  ServiceCategoryProblem.rulesMalformed => l10n.serviceActivityRulesRefused,
  ServiceCategoryProblem.roomUnknown => l10n.serviceActivityRoomRefused,
  ServiceCategoryProblem.practitionerUnknown => l10n.serviceActivityPersonRefused,
  ServiceCategoryProblem.sessionsOff => l10n.serviceActivitySessionsOff,
  ServiceCategoryProblem.failed => l10n.serviceCategorySaveFailed,
};

/// The field a refusal is about; null for one that is about the whole category.
String? _fieldOf(ServiceCategoryProblem problem) => switch (problem) {
  ServiceCategoryProblem.nameTaken || ServiceCategoryProblem.nameRequired => 'categoryName',
  ServiceCategoryProblem.variantUnknown => ActivityField.variant,
  ServiceCategoryProblem.wordsMalformed => ActivityField.words,
  ServiceCategoryProblem.rulesMalformed => ActivityField.rules,
  ServiceCategoryProblem.roomUnknown => ActivityField.rooms,
  ServiceCategoryProblem.practitionerUnknown => ActivityField.people,
  ServiceCategoryProblem.sessionsOff || ServiceCategoryProblem.failed => null,
};

/// Opens the form of [category], or of a new one (null); true when it was saved.
Future<bool> openServiceCategorySheet(BuildContext context, String workspaceId, ServiceCategory? category) {
  final l10n = context.l10n;
  final fields = FormControllers({'categoryName': category?.label ?? ''});
  final activity = ServiceActivityDraft(
    category?.activity ?? const ServiceActivity(),
    locale: Localizations.localeOf(context).languageCode,
  );
  ServiceCategoryProblem? refused;
  ServiceActivityBusiness? business(WidgetRef ref) => ref.read(serviceActivityBusinessProvider(workspaceId));
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: category == null ? l10n.serviceCategoryNewTitle : l10n.serviceCategoryEditTitle,
      submitLabel: MaterialLocalizations.of(ref.context).saveButtonLabel,
      submitKey: const ValueKey('service-category-save'),
      onDispose: () {
        fields.dispose();
        activity.dispose();
      },
      validate: () => {
        if (fields.text('categoryName').trim().isEmpty) 'categoryName': l10n.serviceCategoryNameRequired,
        // bounds that could not be read are the server's to say
        if (business(ref) case ServiceActivityBusiness(:final settings, :final settingProblem))
          if (settings.value case final settings?)
            for (final MapEntry(key: rule, value: problem) in activity.problems(settings).entries)
              ActivityField.rule(rule): settingProblem(l10n, problem),
      },
      refusedFields: () => {
        if (refused case final problem?) ?_fieldOf(problem): serviceCategoryProblemText(l10n, problem),
      },
      onSubmit: () async {
        final problem = refused = await ref.read(serviceCategoryCommandsProvider).save(
          workspaceId,
          id: category?.id,
          label: fields.text('categoryName'),
          activity: business(ref) == null ? const {} : activity.changes,
        );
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
        ServiceActivityFields(workspaceId: workspaceId, categoryId: category?.id, draft: activity),
      ],
    ),
  );
}
