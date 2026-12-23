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
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/service_category_commands.dart';
import '../../domain/service_category.dart';
import '../../providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import '../../providers/service_category_providers.dart';
import '../widgets/ordered_names_table.dart';
import '../widgets/service_category_sheet.dart';

class ServiceCategoriesScreen extends ConsumerWidget {
  const ServiceCategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    // #4795 slice 3 -- a Records page: the names in the business's order, the worded "New" in the bar
    return MasterListPage(
      title: l10n.serviceCategoriesTitle,
      intro: l10n.serviceCategoriesSubtitle,
      create: ListNew(
        key: const ValueKey('service-category-add'),
        label: l10n.serviceCategoryAdd,
        onPressed: workspace == null ? null : () => openServiceCategorySheet(context, workspace.id, null),
      ),
      actions: [HelpDot(l10n.serviceCategoriesTitle, anchor: MoneyHelpAnchor.moneyServiceCategories)],
      table: workspace == null ? const LoadingView() : _table(context, ref, workspace.id),
    );
  }

  Widget _table(BuildContext context, WidgetRef ref, String workspaceId) {
    final commands = ref.read(serviceCategoryCommandsProvider);
    Future<void> done(ServiceCategoryProblem? problem) async {
      if (context.mounted) await _Editor.done(context, ref, workspaceId, problem);
    }

    return OrderedNamesTable<ServiceCategory>(
      prefix: 'service-category',
      read: ref.watch(serviceCategoriesProvider(workspaceId)),
      of: (c) => (id: c.id, name: c.label, builtIn: false, retired: c.retired),
      empty: Text(context.l10n.serviceCategoriesEmpty, key: const ValueKey('service-categories-none')),
      changes: OrderedNameChanges(
        open: (c) => openServiceCategorySheet(context, workspaceId, c),
        move: (active, from, to) async => done(await commands.move(workspaceId, active, from, to)),
        retire: (c, {required retired}) async => done(await commands.setRetired(workspaceId, c.id, retired: retired)),
        retry: () => ref.invalidate(serviceCategoriesProvider(workspaceId)),
      ),
    );
  }
}

/// What the page does: the sheet of a category, and what the server refused of a change.
abstract final class _Editor {
  /// Says what the server refused, and reads the list again.
  static Future<void> done(BuildContext context, WidgetRef ref, String workspaceId, ServiceCategoryProblem? problem) async {
    ref.invalidate(serviceCategoriesProvider(workspaceId));
    if (problem != null && context.mounted) AppSnack.error(context, serviceCategoryProblemText(context.l10n, problem));
  }
}
