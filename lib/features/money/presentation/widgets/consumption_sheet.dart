// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/fact_line.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/providers/event_providers.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/record_consumption.dart';
import '../../domain/price_negotiation.dart';
import '../../domain/service_item.dart';
import '../../providers/money_providers.dart';

/// Bottom sheet recording consumed services onto the monthly bill (#129,
/// ADR 0008): pick an ACTIVE service, a quantity (1–999) and a billing
/// period. Submitting creates a PENDING service_charge event — nothing
/// hits the ledger until the other side confirms.
///
/// [subjectMemberId] is my own member id on the Money tab; admins/owner
/// pass another member's id (with [subjectName] for the title) from the
/// members screen.
Future<void> showConsumptionSheet(
  BuildContext context,
  WidgetRef ref, {
  required String subjectMemberId,
  String? subjectName,
}) async {
  final l10n = context.l10n;
  final workspace = ref.read(currentWorkspaceProvider).value;
  if (workspace == null) return;
  final services = consumptionChoices(await ref.read(servicesProvider.future));
  // #744 — the subject's negotiated unit prices, when they have a deal.
  final negotiated = ref
      .read(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.priceNegotiations)
      ? (await ref
              .read(priceNegotiationProvider(subjectMemberId).future)
              .catchError((Object e, StackTrace st) {
            TraceLogger.instance.warn('money', 'negotiation lookup failed',
                error: e, stackTrace: st);
            return const PriceNegotiation(
                defaultFeeCents: 0, defaultOverageFeeCents: 0);
          }))
          .active
      : null;
  if (!context.mounted) return;
  if (services.isEmpty) {
    AppSnack.info(
      context,
      l10n.consumptionNoServices,
    );
    return;
  }

  final currency = appFormatOf(context).moneyIn(workspace.currencyCode);
  final period = TextEditingController(
    text: currentPeriod(ref.read(clockProvider).now()),
  );
  var service = services.first;
  var quantity = 1;
  final submitted = await showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.xl,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: StatefulBuilder(
        builder: (context, setSheetState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              subjectName == null
                  ? (l10n.consumptionAdd)
                  : (l10n.consumptionAddForMember(subjectName)),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            DropdownButtonFormField<ServiceItem>(
              // #731 — labels grew a stock suffix; never let them clip.
              key: ValueKey('consumption-sheet-service-$subjectMemberId'),
              isExpanded: true,
              initialValue: service,
              decoration: InputDecoration(
                labelText: l10n.eventTypeServiceCharge,
              ),
              items: [
                for (final item in services)
                  DropdownMenuItem(
                    value: item,
                    // #731 — an empty shelf cannot be consumed.
                    enabled: servesQuantity(item, 1),
                    child: Text(
                      _serviceLabel(l10n, item, currency.formatMinor(negotiated?.itemPrice('services', item.id) ?? item.priceCents)),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setSheetState(() => service = v ?? service),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: Text(l10n.purchasesQuantity),
                ),
                IconButton(
                  key: ValueKey('consumption-sheet-a11y-decrease-$subjectMemberId'),
                  tooltip: l10n.a11yDecrease,
                  icon: const Icon(Icons.remove),
                  onPressed: quantity <= 1
                      ? null
                      : () => setSheetState(() => quantity--),
                ),
                Text(
                  '$quantity',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                IconButton(
                  key: ValueKey('consumption-sheet-a11y-increase-$subjectMemberId'),
                  tooltip: l10n.a11yIncrease,
                  icon: const Icon(Icons.add),
                  onPressed: quantity >= 999
                      ? null
                      : () => setSheetState(() => quantity++),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              key: ValueKey('consumption-sheet-period-label-$subjectMemberId'),
              controller: period,
              // #1449 — the button below reads this field, so it has to
              // be rebuilt when the field changes. Typing a period that
              // is not a month used to close the sheet and then write
              // nothing, silently.
              onChanged: (_) => setSheetState(() {}),
              decoration: InputDecoration(
                labelText: l10n.consumptionPeriodLabel,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              key: const ValueKey('consumption-submit'),
              onPressed: consumptionOutcome(
                        service: service,
                        quantity: quantity,
                        period: period.text,
                      ) ==
                      ConsumptionOutcome.filed
                  ? () => Navigator.of(context).pop(true)
                  : null,
              child: Text(
                l10n.moneySubmitPayment,
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (submitted != true) return;

  if (!context.mounted) return;
  // #1449 — application/record_consumption.dart holds the rules: the
  // shelf, the range and the month. The sheet says what was chosen.
  var outcome = ConsumptionOutcome.filed;
  if (!await runGuarded(
    context,
    domain: 'money',
    message: 'record service charge failed',
    errorText: l10n.workspaceGenericError,
    action: () async => outcome = await ref.read(consumptionsProvider).record(
          workspaceId: workspace.id,
          subjectMemberId: subjectMemberId,
          service: service,
          quantity: quantity,
          period: period.text,
        ),
  )) {
    return;
  }
  if (!context.mounted) return;
  // #1449 — a refusal the rules reached after the sheet closed (the shelf
  // emptied meanwhile) is said, never swallowed.
  final refusal = switch (outcome) {
    ConsumptionOutcome.filed => null,
    ConsumptionOutcome.insufficientStock => l10n.consumptionRefusedStock,
    ConsumptionOutcome.serviceInactive => l10n.consumptionRefusedInactive,
    ConsumptionOutcome.quantityOutOfRange => l10n.consumptionRefusedQuantity,
    ConsumptionOutcome.periodNotAMonth => l10n.consumptionRefusedPeriod,
  };
  if (refusal != null) {
    AppSnack.error(context, refusal);
    return;
  }
  AppSnack.success(
    context,
    l10n.consumptionRecorded,
  );
  ref.invalidate(eventsProvider);
}

/// A service in the picker: its name, then its price and what is left of it
/// (#3767: the separators are messages, not literals).
String _serviceLabel(AppLocalizations l10n, ServiceItem item, String price) =>
    l10n.titleDashDetail(
      item.name,
      factLine(l10n, [
        price,
        if (item.stock == 0)
          l10n.serviceOutOfStock
        else if (item.stock != null)
          l10n.serviceStockCount(item.stock!),
      ]),
    );
