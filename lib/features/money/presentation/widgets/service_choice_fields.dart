// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two choices of the service editor that read their own list: the category, and the unit a service is sold in.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/service_item.dart';
import '../../providers/service_sale_unit_provider.dart';
import 'line_unit_picker.dart' show LineUnitPicker;
import 'service_category_picker.dart';

/// The category, picked among the business's own: the active ones, none, and the one the service already holds when it has
/// been retired since (it stays, marked, and is not offered to another service).
class ServiceCategoryField extends StatelessWidget {
  const ServiceCategoryField({super.key, required this.workspaceId, required this.held, required this.category});

  final String workspaceId;
  final ServiceItem? held;
  final ValueNotifier<({String id, String label})> category;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: category,
    builder: (context, current, _) => ServiceCategoryPicker(
      dropdownKey: const ValueKey('services-category'),
      workspaceId: workspaceId,
      value: current.id,
      held: held?.categoryId,
      noneLabel: context.l10n.servicesCategoryNone,
      onChanged: (c) => category.value = (id: c?.id ?? '', label: c?.label ?? ''),
    ),
  );
}

/// The unit the service is sold in, its own value; shown for a service already kept, where the composition root wires it.
class ServiceSaleUnitField extends ConsumerWidget {
  const ServiceSaleUnitField({super.key, required this.workspaceId, required this.serviceId, required this.picked});

  final String workspaceId;
  final String serviceId;
  final ValueNotifier<String?> picked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(serviceSaleUnitSaverProvider) == null) return const SizedBox.shrink();
    final held = ref.watch(serviceSaleUnitProvider((workspaceId: workspaceId, serviceId: serviceId))).value ?? ''; // empty-ok: only the start of a picker; an unread unit shows none
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: ValueListenableBuilder<String?>(
        valueListenable: picked,
        builder: (context, value, _) => LineUnitPicker(
          key: const ValueKey('services-sale-unit'),
          workspaceId: workspaceId,
          value: value ?? held,
          label: context.l10n.servicesSaleUnit,
          onChanged: (code) => picked.value = code,
        ),
      ),
    );
  }
}
