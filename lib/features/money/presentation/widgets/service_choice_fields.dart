// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two choices of the service editor that read their own list: the category, and the unit a service is sold in.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/invoice_services.dart' show InvoiceService;
import '../../domain/line_unit.dart';
import '../../domain/service_item.dart';
import '../../providers/line_unit_offer.dart' show freeLineUnits, offeredLineUnit, watchBusinessUnits;
import '../../providers/service_sale_unit_provider.dart';
import '../../providers/standalone_invoice_providers.dart' show invoiceServicesProvider;
import '../standalone/line_unit_text.dart' show freeLineUnitName;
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

/// The unit the service is sold in, its own value, where the composition root wires it: of a new service ([serviceId]
/// null) it is kept once the service is saved.
class ServiceSaleUnitField extends ConsumerWidget {
  const ServiceSaleUnitField({super.key, required this.workspaceId, this.serviceId, required this.picked});

  final String workspaceId;
  final String? serviceId;
  final ValueNotifier<String?> picked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(serviceSaleUnitSaverProvider) == null) return const SizedBox.shrink();
    final id = serviceId;
    final held = id == null ? '' : ref.watch(serviceSaleUnitProvider((workspaceId: workspaceId, serviceId: id))).value ?? ''; // empty-ok: only the start of a picker; an unread unit shows none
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

/// What each service of [workspaceId] is sold in, as the list of the services says it: the unit an invoice starts with, and
/// how long one of it lasts. The units come from the one read the invoices pick their services from, so the list asks the
/// server once and not for each row. A service this read does not hold (an inactive one), or a read that is not there yet,
/// says the length alone; one without a length says nothing then.
String Function(ServiceItem service) watchServiceUnitWords(WidgetRef ref, AppLocalizations l10n, String workspaceId) {
  final sold = {for (final s in ref.watch(invoiceServicesProvider(workspaceId)).value ?? const <InvoiceService>[]) s.id: s.soldIn}; // empty-ok: an unread unit is left out, never guessed
  final units = freeLineUnits(business: watchBusinessUnits(ref, workspaceId));
  return (service) => [
    if (sold[service.id] case final code?) freeLineUnitName(l10n, offeredLineUnit(units, code) ?? LineUnit(code: code)),
    if (service.durationMinutes case final minutes?) l10n.servicesDurationShort(minutes),
  ].join(' · ');
}
