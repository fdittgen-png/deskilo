// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a till says where no item can be rung up: an empty till, an empty page of its layout, and the buttons that change it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/form_kit.dart' show FormGap;
import '../domain/till_reach.dart';
import '../providers/goods_form_provider.dart';
import '../providers/till_item_providers.dart';

/// **Choose items** and, with [withNew], **New item**, for who may use them; everybody else reads whom to ask. On a narrow
/// window a button is as wide as the page, on a wider one the buttons stand in the middle.
class TillItemDoors extends ConsumerWidget {
  const TillItemDoors({super.key, required this.workspaceId, this.tillId, this.page, this.withNew = false});

  final String workspaceId;

  /// The till on the screen, where there is one.
  final String? tillId;

  /// The page of the layout that has no item; null for the whole till.
  final String? page;

  /// Whether a new item is offered too.
  final bool withNew;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final choose = ref.watch(tillItemChooserProvider);
    final make = withNew ? ref.watch(newGoodsFormProvider) : null;
    if (choose == null && make == null) {
      return Text(l10n.tillAskItemManager, key: const ValueKey('till-ask-item-manager'), textAlign: TextAlign.center);
    }
    final buttons = [
      if (choose != null)
        FilledButton(
          key: const ValueKey('till-choose-items'),
          onPressed: () => unawaited(choose(context, ref, workspaceId: workspaceId, page: page, tillId: tillId)),
          child: Text(l10n.tillChooseItems, textAlign: TextAlign.center),
        ),
      if (make != null)
        OutlinedButton(
          key: const ValueKey('till-new-item'),
          onPressed: () => unawaited(make(context, ref, workspaceId: workspaceId)),
          child: Text(l10n.tillNewItem, textAlign: TextAlign.center),
        ),
    ];
    return WindowClass.of(context).atLeast(WindowClass.medium)
        ? Wrap(alignment: WrapAlignment.center, spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: buttons)
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.sm, children: buttons);
  }
}

/// A till on which no item can be sold: says so and has the buttons that change it.
class TillNothingToSell extends StatelessWidget {
  const TillNothingToSell({super.key, required this.workspaceId, this.tillId});

  final String workspaceId;
  final String? tillId;

  @override
  Widget build(BuildContext context) => _Notice(
    key: const ValueKey('till-nothing-to-sell'),
    text: context.l10n.tillNothingToSell,
    children: [TillItemDoors(workspaceId: workspaceId, tillId: tillId, withNew: true)],
  );
}

/// A page of the layout without an item to ring up: says why. A page whose items are placed at another screen size offers all
/// the items; a category that has none offers the choice of items first.
class TillEmptyPageNotice extends StatelessWidget {
  const TillEmptyPageNotice({super.key, required this.kind, required this.page, required this.onAllItems, required this.workspaceId, this.tillId});

  final TillEmptyPage kind;

  /// The page's name.
  final String page;

  /// Shows every item the business sells.
  final VoidCallback onAllItems;

  final String workspaceId;
  final String? tillId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    const allKey = ValueKey('till-page-all-items');
    return _Notice(
      key: const ValueKey('till-page-empty'),
      text: kind == TillEmptyPage.otherSize ? l10n.tillPageOtherSize(page) : l10n.tillPageNoItem(page),
      children: [
        if (kind == TillEmptyPage.otherSize)
          FilledButton(key: allKey, onPressed: onAllItems, child: Text(l10n.tillAllItems))
        else ...[
          TillItemDoors(workspaceId: workspaceId, tillId: tillId, page: page),
          OutlinedButton(key: allKey, onPressed: onAllItems, child: Text(l10n.tillAllItems)),
        ],
      ],
    );
  }
}

/// A sentence over its buttons, across a narrow window and in the middle of a wider one.
class _Notice extends StatelessWidget {
  const _Notice({super.key, required this.text, required this.children});

  final String text;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final narrow = !WindowClass.of(context).atLeast(WindowClass.medium);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: narrow ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
        children: [
          Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
          for (final child in children) ...[const FormGap(), child],
        ],
      ),
    );
  }
}
