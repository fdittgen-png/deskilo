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
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_title.dart';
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
    return Scaffold(
      appBar: AppBar(
        // #4618 -- a page reached by a link has a way back
        leading: PageBackButton.fallback(context),
        title: PageTitle(l10n.tillCategoriesTitle),
        actions: [
          HelpDot(
            l10n.tillCategoriesTitle,
            anchor: HelpAnchor.moneyTillCategories,
          ),
        ],
      ),
      floatingActionButton: id == null
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('till-category-add'),
              onPressed: () => _edit(
                context,
                ref,
                id,
                null,
                ref.read(tillCategoriesProvider(id)).value ??
                    const <TillCategory>[],
              ), // empty-ok: the server refuses a name taken
              icon: const Icon(Icons.add),
              label: Text(l10n.tillCategoriesAdd),
            ),
      body: id == null
          ? const LoadingView()
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                kFabSafeBottom,
              ),
              children: [
                Text(l10n.tillCategoriesSubtitle),
                const FormGap(),
                AsyncReadBody.part(
                  value: ref.watch(tillCategoriesProvider(id)),
                  isEmpty: (rows) => rows.isEmpty,
                  refusal: (e) => drawerRefusalWords(l10n, e),
                  retryKey: const ValueKey('till-categories-retry'),
                  onRetry: () => ref.invalidate(tillCategoriesProvider(id)),
                  data: (rows) {
                    final ordered = tillCategoriesInOrder(rows);
                    return Column(
                      children: [
                        for (final (i, c) in ordered.indexed)
                          _tile(context, ref, id, ordered, i, c),
                      ],
                    );
                  },
                ),
              ],
            ),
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
    final words = WidgetsLocalizations.of(context);
    return ListTile(
      key: ValueKey('till-category-row-${c.code}'),
      title: Text(
        c.archived ? l10n.tillCategoriesArchivedName(c.name) : c.name,
      ),
      onTap: () => _edit(context, ref, id, c, ordered),
      trailing: Row(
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
      ),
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
