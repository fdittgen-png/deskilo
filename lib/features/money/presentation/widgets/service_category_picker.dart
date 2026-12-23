// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one picker of a service category: the business's active categories, the one already held when it has been retired since
// (it stays, marked, and is not offered to another record), and, when asked, a choice of none. A failed read of the categories
// is shown under the picker by the shared failure view, with Try again. Whoever may save a category makes a new one from the
// end of the list.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_new_item.dart';
import '../../domain/service_category.dart';
import '../../providers/service_category_providers.dart';
import '../screens/money_view_data.dart';
import 'service_category_sheet.dart';

/// Picks one of the service categories of [workspaceId].
class ServiceCategoryPicker extends ConsumerWidget {
  const ServiceCategoryPicker({
    super.key,
    required this.workspaceId,
    required this.value,
    required this.onChanged,
    this.held,
    this.helper,
    this.noneLabel,
    this.fieldKey,
    this.dropdownKey,
  });

  final String workspaceId;

  /// The chosen category's id; null or empty when none is chosen.
  final String? value;

  /// The category the record already holds: offered even when it has been retired.
  final String? held;

  /// The words under the picker, unless the categories say something there.
  final String? helper;

  /// The words of the "no category" choice, offered (as the empty id) only when given.
  final String? noneLabel;

  /// The form-errors key the problem of the field is said under.
  final String? fieldKey;
  final Key? dropdownKey;

  /// The chosen category, or null for none.
  final ValueChanged<ServiceCategory?> onChanged;

  /// Asks for a new category and chooses it once it is saved and read again with the others.
  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final before = await ref.read(serviceCategoriesProvider(workspaceId).future);
    if (!context.mounted || !await openServiceCategorySheet(context, workspaceId, null) || !context.mounted) return;
    final known = {for (final c in before) c.id};
    final after = await ref.read(serviceCategoriesProvider(workspaceId).future);
    final made = after.where((c) => !known.contains(c.id)).firstOrNull;
    if (made != null && context.mounted) onChanged(made);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(serviceCategoriesProvider(workspaceId));
    final error = read.hasValue ? null : read.error;
    final failed = error != null;
    final all = read.value ?? const <ServiceCategory>[]; // empty-ok: only options; a failed read says so below
    final options = [
      for (final c in all)
        if (!c.retired || c.id == held) c,
    ];
    final none = noneLabel;
    final chosen = options.any((c) => c.id == value) ? value : (none == null ? null : '');
    final field = DropdownWithNew(
      dropdownKey: dropdownKey,
      fieldKey: fieldKey,
      label: l10n.servicesCategory,
      value: chosen,
      helper: !failed && read.hasValue && options.isEmpty ? l10n.serviceCategoriesEmpty : helper,
      items: [
        if (none != null) ('', none),
        for (final c in options) (c.id, c.retired ? l10n.servicesCategoryRetired(c.label) : c.label),
      ],
      newLabel: l10n.serviceCategoryAdd,
      onNew: read.hasValue && MoneyViewData.mayChangeSettings(ref) ? () => _add(context, ref) : null,
      onChanged: failed ? null : (v) => onChanged(options.where((c) => c.id == v).firstOrNull),
    );
    if (error == null) return field;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        field,
        ReadFailureBanner(
          error: error,
          retryKey: const ValueKey('service-categories-retry'),
          onRetry: () => ref.invalidate(serviceCategoriesProvider(workspaceId)),
        ),
      ],
    );
  }
}
