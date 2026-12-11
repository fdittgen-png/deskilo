// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4530 (STK-08) -- the business's till categories, from the Master data page: the chips the till groups its keys under,
// in the order the till shows them. Who configures the tills adds a category, renames it, moves it up or down and
// archives it; an archived category stays on the groups and items that hold it and is no longer offered.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/till_drawer_commands.dart';
import '../../domain/till_category.dart';
import '../../providers/till_drawer_providers.dart';
import 'drawer_text.dart';

/// The till categories of [workspaceId].
class TillCategoriesScreen extends ConsumerWidget {
  const TillCategoriesScreen({super.key, required this.workspaceId});

  final String? workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = workspaceId;
    // #4795 slice 8 -- the records recipe: the page's bar with its one worded action, the categories in a records
    // table kept in the till's order (no column sorts it), each row moved up or down in place
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.tillCategoriesTitle,
        actions: [
          if (id != null)
            pageBarAction(
              key: const ValueKey('till-category-add'),
              label: l10n.tillCategoriesAdd,
              onPressed: () => _edit(
                context,
                ref,
                id,
                null,
                ref.read(tillCategoriesProvider(id)).value ??
                    const <TillCategory>[],
              ), // empty-ok: the server refuses a name taken
            ),
          HelpDot(
            l10n.tillCategoriesTitle,
            anchor: MoneyHelpAnchor.moneyTillCategories,
          ),
        ],
      ),
      body: id == null
          ? const LoadingView()
          : Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.tillCategoriesSubtitle),
                  const FormGap(),
                  Expanded(
                    child: AsyncReadBody(
                      value: ref.watch(tillCategoriesProvider(id)),
                      isEmpty: (rows) => rows.isEmpty,
                      refusal: (e) => drawerRefusalWords(l10n, e),
                      retryKey: const ValueKey('till-categories-retry'),
                      onRetry: () => ref.invalidate(tillCategoriesProvider(id)),
                      data: (rows) => _table(context, ref, id, tillCategoriesInOrder(rows)),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _table(BuildContext context, WidgetRef ref, String id, List<TillCategory> ordered) {
    final l10n = context.l10n;
    String name(TillCategory c) => c.archived ? l10n.tillCategoriesArchivedName(c.name) : c.name;
    return RecordsTable<TillCategory>(
      tableId: 'till-categories',
      rows: ordered,
      keyOf: (c) => c.code,
      searchText: name,
      onOpen: (c) => _edit(context, ref, id, c, ordered),
      empty: const SizedBox.shrink(),
      columns: [
        RecordColumn(
          id: 'name',
          label: l10n.tillCategoriesName,
          hideable: false,
          cell: (context, c) => Row(
            key: ValueKey('till-category-row-${c.code}'),
            children: [
              Expanded(child: Text(name(c), overflow: TextOverflow.ellipsis)),
              _moves(context, ref, id, ordered, ordered.indexOf(c)),
            ],
          ),
        ),
      ],
      cardBuilder: (context, c) => _tile(context, ref, id, ordered, ordered.indexOf(c), c),
    );
  }

  Widget _tile(
    BuildContext context,
    WidgetRef ref,
    String id,
    List<TillCategory> ordered,
    int i,
    TillCategory c,
  ) {
    final l10n = context.l10n;
    return ListTile(
      key: ValueKey('till-category-row-${c.code}'),
      title: Text(
        c.archived ? l10n.tillCategoriesArchivedName(c.name) : c.name,
      ),
      onTap: () => _edit(context, ref, id, c, ordered),
      trailing: _moves(context, ref, id, ordered, i),
    );
  }

  /// The row's up and down: the category at [i] changes places with its neighbour.
  Widget _moves(BuildContext context, WidgetRef ref, String id, List<TillCategory> ordered, int i) {
    final words = WidgetsLocalizations.of(context);
    final c = ordered[i];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: ValueKey('till-category-up-${c.code}'),
            tooltip: words.reorderItemUp,
            icon: const Icon(Icons.arrow_upward),
            onPressed: i == 0
                ? null
                : () => _move(context, ref, id, ordered, i, i - 1),
          ),
          IconButton(
            key: ValueKey('till-category-down-${c.code}'),
            tooltip: words.reorderItemDown,
            icon: const Icon(Icons.arrow_downward),
            onPressed: i == ordered.length - 1
                ? null
                : () => _move(context, ref, id, ordered, i, i + 1),
          ),
      ],
    );
  }

  /// The category at [i] and the one at [j] change places: the list is numbered again by tens, and each category whose
  /// place changes is saved.
  Future<void> _move(
    BuildContext context,
    WidgetRef ref,
    String id,
    List<TillCategory> ordered,
    int i,
    int j,
  ) async {
    final commands = ref.read(tillDrawerCommandsProvider(id));
    final moved = [...ordered];
    final held = moved[i];
    moved[i] = moved[j];
    moved[j] = held;
    try {
      for (final (k, c) in moved.indexed) {
        if (c.position != (k + 1) * 10) {
          await commands.saveTillCategory(
            code: c.code,
            name: c.name,
            position: (k + 1) * 10,
          );
        }
      }
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'a till category could not be moved',
        error: e,
        stackTrace: st,
      );
      if (context.mounted) {
        AppSnack.error(context, drawerProblemText(context.l10n, e));
      }
    }
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    String id,
    TillCategory? category,
    List<TillCategory> others,
  ) async {
    final saved = await _showTillCategorySheet(
      context,
      ref.read(tillDrawerCommandsProvider(id)),
      category: category,
      others: others,
    );
    if (saved && context.mounted) {
      AppSnack.success(context, context.l10n.tillCategoriesSaved);
    }
  }
}

/// Opens the sheet for a new category (null [category]) or an existing one; true when it was saved.
Future<bool> _showTillCategorySheet(
  BuildContext context,
  TillDrawerCommands commands, {
  TillCategory? category,
  required List<TillCategory> others,
}) {
  final l10n = context.l10n;
  final fields = FormControllers({'name': category?.name ?? ''});
  var archived = category?.archived ?? false;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: category == null
          ? l10n.tillCategoriesAdd
          : l10n.tillCategoriesEdit,
      submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
      submitKey: const ValueKey('till-category-save'),
      onDispose: fields.dispose,
      validate: () {
        final problems = checkTillCategory(
          name: fields.text('name'),
          code: category?.code,
          others: others,
        );
        return {
          if (problems.contains(TillCategoryProblem.nameMissing))
            'name': l10n.tillCategoriesNameMissing,
          if (problems.contains(TillCategoryProblem.nameTooLong))
            'name': l10n.tillCategoriesNameTooLong(kTillCategoryNameMaxLength),
          if (problems.contains(TillCategoryProblem.nameTaken))
            'name': l10n.tillCategoriesNameTaken,
        };
      },
      onSubmit: () async {
        try {
          await commands.saveTillCategory(
            code: category?.code,
            name: fields.text('name'),
            archived: category == null ? null : archived,
          );
          return null;
        } on Object catch (e, st) {
          TraceLogger.instance.warn(
            'money',
            'the till category was refused',
            error: e,
            stackTrace: st,
          );
          return drawerProblemText(l10n, e);
        }
      },
      builder: (context, refresh) => [
        AppTextField(
          key: const ValueKey('till-category-name'),
          controller: fields[TillCategoryField.name.name],
          fieldKey: 'name',
          label: l10n.tillCategoriesName,
          maxLength: kTillCategoryNameMaxLength,
          autofocus: true,
        ),
        if (category != null) ...[
          const FormGap(),
          AppSwitchRow(
            key: const ValueKey('till-category-archived'),
            title: l10n.tillCategoriesArchived,
            value: archived,
            onChanged: (on) {
              archived = on;
              refresh();
            },
          ),
          Text(
            l10n.tillCategoriesArchivedHelp,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    ),
  );
}
