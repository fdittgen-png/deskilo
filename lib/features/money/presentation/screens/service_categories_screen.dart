// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4529 -- Master data › Expense categories: the categories an expense or a receipt is filed under, as the business keeps them.
// The owner adds one, renames one, puts them in order and retires one that is no longer used (it stays on what was filed under
// it, and can be brought back). Nothing is deleted.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/page_measures.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/service_category_commands.dart';
import '../../domain/service_category.dart';
import '../../providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import '../../providers/service_category_providers.dart';

/// What the refusal of a change says.
String _problemText(AppLocalizations l10n, ServiceCategoryProblem problem) => switch (problem) {
  ServiceCategoryProblem.nameTaken => l10n.serviceCategoryNameTaken,
  ServiceCategoryProblem.nameRequired => l10n.serviceCategoryNameRequired,
  ServiceCategoryProblem.failed => l10n.serviceCategorySaveFailed,
};

class ServiceCategoriesScreen extends ConsumerWidget {
  const ServiceCategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return Scaffold(
      appBar: AppBar(
        // #4618 -- a page reached by a link has a way back
        leading: PageBackButton.fallback(context),
        title: PageTitle(l10n.serviceCategoriesTitle),
        actions: [HelpDot(l10n.serviceCategoriesTitle, anchor: HelpAnchor.moneyServiceCategories)],
      ),
      floatingActionButton: workspace == null
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('service-category-add'),
              onPressed: () => _Editor.open(context, ref, workspace.id, null),
              icon: const Icon(Icons.add),
              label: Text(l10n.serviceCategoryAdd),
            ),
      body: workspace == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(l10n.serviceCategoriesSubtitle),
                      const FormGap(),
                      AsyncReadBody<List<ServiceCategory>>.part(
                        value: ref.watch(serviceCategoriesProvider(workspace.id)),
                        onRetry: () => ref.invalidate(serviceCategoriesProvider(workspace.id)),
                        data: (all) => _Lists(workspaceId: workspace.id, all: all),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// What the page does: the sheet of a category, and the changes the cards make.
abstract final class _Editor {
  /// Says what the server refused, and reads the list again.
  static Future<void> done(BuildContext context, WidgetRef ref, String workspaceId, ServiceCategoryProblem? problem) async {
    ref.invalidate(serviceCategoriesProvider(workspaceId));
    if (problem != null && context.mounted) AppSnack.error(context, _problemText(context.l10n, problem));
  }

  static Future<void> open(BuildContext context, WidgetRef ref, String workspaceId, ServiceCategory? category) async {
    final l10n = context.l10n;
    final commands = ref.read(serviceCategoryCommandsProvider);
    final fields = FormControllers({'categoryName': category?.label ?? ''});
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: category == null ? l10n.serviceCategoryNewTitle : l10n.serviceCategoryEditTitle,
        submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
        submitKey: const ValueKey('service-category-save'),
        onDispose: fields.dispose,
        validate: () => {
          if (fields.text('categoryName').trim().isEmpty) 'categoryName': l10n.serviceCategoryNameRequired,
        },
        onSubmit: () async {
          final problem = await commands.save(workspaceId, id: category?.id, label: fields.text('categoryName'));
          ref.invalidate(serviceCategoriesProvider(workspaceId));
          return problem == null ? null : _problemText(l10n, problem);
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
}

class _Lists extends ConsumerWidget {
  const _Lists({required this.workspaceId, required this.all});

  final String workspaceId;
  final List<ServiceCategory> all;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final commands = ref.read(serviceCategoryCommandsProvider);
    final active = [for (final c in all) if (!c.retired) c];
    final retired = [
      for (final c in all)
        if (c.retired) c,
    ];
    if (active.isEmpty && retired.isEmpty) return Text(l10n.serviceCategoriesEmpty, key: const ValueKey('service-categories-none'));
    Future<void> move(int from, int to) async {
      final problem = await commands.move(workspaceId, active, from, to);
      if (context.mounted) await _Editor.done(context, ref, workspaceId, problem);
    }

    Future<void> retire(ServiceCategory c, {required bool retired}) async {
      final problem = await commands.setRetired(workspaceId, c.id, retired: retired);
      if (context.mounted) await _Editor.done(context, ref, workspaceId, problem);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, c) in active.indexed)
          Card(
            key: ValueKey('service-category-${c.id}'),
            child: ListTile(
              key: ValueKey('service-category-open-${c.id}'),
              title: Text(c.label),
              onTap: () => _Editor.open(context, ref, workspaceId, c),
              trailing: Wrap(
                children: [
                  IconButton(
                    key: ValueKey('service-category-up-${c.id}'),
                    tooltip: l10n.serviceCategoryMoveUp,
                    icon: const Icon(Icons.arrow_upward),
                    onPressed: i == 0 ? null : () => move(i, i - 1),
                  ),
                  IconButton(
                    key: ValueKey('service-category-down-${c.id}'),
                    tooltip: l10n.serviceCategoryMoveDown,
                    icon: const Icon(Icons.arrow_downward),
                    onPressed: i == active.length - 1 ? null : () => move(i, i + 1),
                  ),
                  IconButton(
                    key: ValueKey('service-category-retire-${c.id}'),
                    tooltip: l10n.serviceCategoryRetire,
                    icon: const Icon(Icons.archive_outlined),
                    onPressed: () => retire(c, retired: true),
                  ),
                ],
              ),
            ),
          ),
        if (retired.isNotEmpty) ...[
          const FormGap.large(),
          Text(l10n.serviceCategoryRetiredSection, style: Theme.of(context).textTheme.titleSmall),
          const FormGap.small(),
          for (final c in retired)
            Card(
              key: ValueKey('service-category-${c.id}'),
              child: ListTile(
                title: Text(c.label),
                subtitle: Text(l10n.serviceCategoryRetiredMark),
                trailing: TextButton(
                  key: ValueKey('service-category-restore-${c.id}'),
                  onPressed: () => retire(c, retired: false),
                  child: Text(l10n.expenseCategoryRestore),
                ),
              ),
            ),
        ],
      ],
    );
  }
}
