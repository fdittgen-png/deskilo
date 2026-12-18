// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 3 -- the one recipe of a master-data list (bank accounts, categories, profiles, roles…): a Records page.
// The page's bar with its one worded "New …" action (never a floating button, never an icon alone), a sentence
// saying what the list is for, and the list as a `RecordsTable` that fills the route's measure (a table at the desk,
// cards on a phone). A row opens its edit task on the kit's task surface (`showTask`: a sheet on a phone, the side
// panel at the desk). The page never caps its own width and never repeats its title inside the column: the route
// declares the measure (route_classes.dart) and the bar or the desk's crumbs name the page.
//
// A list that retires rather than deletes takes [retireActions] and [retiredChips]: one "Retire" / "Bring back" and
// one "In use" / "Retired" for every such list.
//
// A page gives only what is its own: its title, its sentence, its "New" and its table (columns, chips and row
// actions). The phone's card of a row is [RecordCard]: the row's name and facts, and the same row actions as
// buttons, keyed per row so a test and the recorder press what a person presses.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../theme/app_spacing.dart';
import '../form_kit.dart';
import 'kit_metrics.dart';
import 'page_bar.dart';
import 'records_table.dart';

/// The one main action of a list: worded ("New account"), keyed, and disabled while [onPressed] is null.
@immutable
class ListNew {
  const ListNew({required this.key, required this.label, required this.onPressed});

  final Key key;
  final String label;
  final VoidCallback? onPressed;
}

/// The widths of the recipe.
abstract final class MasterListMetrics {
  /// The sentence above the table.
  // content-fit: a paragraph above a table reads in lines of about eighty characters at the desk
  static const double introMaxWidth = 720;
}

/// A master-data list as a Records page: [title] in the bar with [create] and the page's other [actions] (its help),
/// [intro] saying what the list is for, and [table] filling the rest.
class MasterListPage extends StatelessWidget {
  const MasterListPage({
    required this.title,
    required this.table,
    this.intro,
    this.introKey,
    this.create,
    this.actions = const [],
    this.bottom,
    super.key,
  });

  final String title;

  /// Below the title: the tabs of a list that has several (`AppTabBar.bottom`).
  final PreferredSizeWidget? bottom;

  /// The list: a `RecordsTable`, or what stands in for it while the business is not known yet.
  final Widget table;
  final String? intro;

  /// The sentence's own key, where a test or the recorder reads it.
  final Key? introKey;
  final ListNew? create;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: pageBar(
      context,
      title: title,
      actions: [
        if (create case final c?) pageBarAction(key: c.key, label: c.label, onPressed: c.onPressed),
        ...actions,
      ],
      bottom: bottom,
    ),
    body: Padding(
      padding: AppSpacing.gutterAll,
      // #4795 -- a page too short for its sentence and a table (a phone with its keyboard up) scrolls: the sentence
      // moves away and the table keeps the page's height.
      child: LayoutBuilder(
        builder: (context, box) {
          final floor = MediaQuery.textScalerOf(context).scale(KitMetrics.recordsFloor);
          final short = box.maxHeight < 2 * floor;
          final words = intro;
          if (words == null || !short) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (words != null) ...[_intro(words), const FormGap()],
                Expanded(child: table),
              ],
            );
          }
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _intro(words),
                const FormGap(),
                // Never shorter than the table's floor: one scroll, never a scroll inside a scroll.
                SizedBox(height: math.max(box.maxHeight, floor), child: table),
              ],
            ),
          );
        },
      ),
    ),
  );

  Widget _intro(String words) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: MasterListMetrics.introMaxWidth),
      child: Text(words, key: introKey),
    ),
  );
}

/// What a records table shows of a read list: its rows (none while unread or failed: the table then says loading
/// or the failure with its "Try again", never an empty list), its state and why it failed.
extension RecordsOfRead<T> on AsyncValue<List<T>> {
  List<T> get recordRows => value ?? const []; // empty-ok: the table shows loading or failed while it is not read

  RecordsState get recordsState => switch (this) {
    AsyncData() => RecordsState.ready,
    AsyncError() => RecordsState.failed,
    _ => RecordsState.loading,
  };
}

/// A row of a master list as a card on a phone: [title], [subtitle], and the row's [actions] as buttons, each keyed
/// by [keyOf] (the same actions the desk's row menu offers).
class RecordCard<T> extends StatelessWidget {
  const RecordCard({
    required this.row,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.keyOf,
    super.key,
  });

  final T row;
  final String title;
  final String? subtitle;
  final List<RecordAction<T>> actions;

  /// The key of an action's button; none when null.
  final Key Function(RecordAction<T> action)? keyOf;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: actions.isEmpty
        ? null
        : Wrap(
            children: [
              for (final a in actions)
                IconButton(
                  key: keyOf?.call(a),
                  tooltip: a.unavailable ?? a.label,
                  icon: Icon(a.icon),
                  onPressed: a.unavailable == null ? () => a.onRun(row) : null,
                ),
            ],
          ),
  );
}

/// The action of a row a business retires rather than deletes: "Retire" while it is in use ([retired] false),
/// "Bring back" once retired; keyed `retire` and `restore`.
List<RecordAction<T>> retireActions<T>(
  AppLocalizations l10n, {
  required bool retired,
  required void Function(T row, {required bool retired}) run,
}) => [
  if (retired)
    RecordAction(
      id: 'restore',
      label: l10n.expenseCategoryRestore,
      icon: Icons.unarchive_outlined,
      onRun: (r) => run(r, retired: false),
    )
  else
    RecordAction(
      id: 'retire',
      label: l10n.expenseCategoryRetire,
      icon: Icons.archive_outlined,
      onRun: (r) => run(r, retired: true),
    ),
];

/// The chips of a list that retires: "In use" and "Retired".
List<RecordChip<T>> retiredChips<T>(AppLocalizations l10n, bool Function(T row) retired) => [
  RecordChip(id: 'in-use', label: l10n.masterListInUse, keeps: (r) => !retired(r)),
  RecordChip(id: 'retired', label: l10n.expenseCategoryRetiredMark, keeps: retired),
];
