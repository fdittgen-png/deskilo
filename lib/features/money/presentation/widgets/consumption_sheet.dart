// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/problem_report.dart';
import '../../../../core/i18n/fact_line.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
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
/// #5143 — the sheet saves before it closes: a refusal or a lost connection
/// keeps it open with what was entered. The price shown is the price filed
/// (the subject's deal in force, else the catalogue's), and one entry keeps
/// one request id, so a second press or a retry never files twice. #5248 —
/// the deal applies only while Price negotiations is on.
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
  final services = await guardRead<List<ServiceItem>?>(
    domain: 'money',
    message: 'consumption services read failed',
    read: () async => consumptionChoices(await ref.read(servicesProvider.future)),
    fallback: (_) => null,
  );
  if (!context.mounted) return;
  if (services == null || services.isEmpty) {
    services == null
        ? AppSnack.error(context, l10n.readStateFailed)
        : AppSnack.info(context, l10n.consumptionNoServices);
    return;
  }
  final sheet = _ConsumptionEntry(
    l10n: l10n,
    workspaceId: workspace.id,
    subjectMemberId: subjectMemberId,
    services: services,
    currency: appFormatOf(context).moneyIn(workspace.currencyCode),
    today: ref.read(clockProvider).now(),
    dealsOn: ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.priceNegotiations),
  );
  await sheet.readDeal(ref);
  if (!context.mounted) return;
  final filed = await showScopedFormSheet(
    context,
    (scope) => sheet.form(
      scope,
      subjectName == null ? l10n.consumptionAdd : l10n.consumptionAddForMember(subjectName),
    ),
  );
  if (!filed || !context.mounted) return;
  AppSnack.success(context, l10n.consumptionRecorded);
}

/// One open consumption sheet: what was entered, the deal read for it, and
/// the request id of the entry.
class _ConsumptionEntry {
  _ConsumptionEntry({
    required this.l10n,
    required this.workspaceId,
    required this.subjectMemberId,
    required this.services,
    required this.currency,
    required this.today,
    required this.dealsOn,
  }) : service = services.first;

  final AppLocalizations l10n;
  final String workspaceId;
  final String subjectMemberId;
  final List<ServiceItem> services;
  final MoneyFormat currency;
  final DateTime today;

  /// #5248 — whether Price negotiations is on: off, no deal is read or applied.
  final bool dealsOn;

  final _intent = SameIntent();

  /// The unit price the server answered when it was not the one shown.
  final _answered = <String, int>{};

  ServiceItem service;
  int quantity = 1;
  FieldErrors refused = const {};

  /// The subject's deal, or the failure of its read (then no price is shown
  /// and nothing can be filed until it is read).
  PriceNegotiation? _deal;
  Object? _dealError;

  Future<void> readDeal(WidgetRef scope) async {
    if (!dealsOn) return;
    final (deal, error) = await guardRead<(PriceNegotiation?, Object?)>(
      domain: 'money',
      message: 'negotiation lookup failed',
      read: () async => (await scope.read(priceNegotiationProvider(subjectMemberId).future), null),
      fallback: (e) => (null, e),
    );
    _deal = deal;
    _dealError = error;
  }

  int? unitOf(ServiceItem item) =>
      _dealError != null ? null : _answered[item.id] ?? serviceUnitPrice(item, _deal, today: today, dealsOn: dealsOn);

  AppFormSheet form(WidgetRef scope, String title) {
    final fields = FormControllers({'consumptionPeriod': currentPeriod(today)});
    return AppFormSheet(
      title: title,
      submitLabel: l10n.moneySubmitPayment,
      submitKey: const ValueKey('consumption-submit'),
      onDispose: fields.dispose,
      validate: () => _refusalFields(
        l10n,
        consumptionOutcome(service: service, quantity: quantity, period: fields.text('consumptionPeriod')),
      ),
      refusedFields: () => refused,
      onSubmit: () => _submit(scope, fields.text('consumptionPeriod').trim()),
      builder: (context, refresh) => [
        if (_dealError case final error?)
          ReadFailureBanner(
            key: const ValueKey('consumption-price-unread'),
            error: error,
            onRetry: () async {
              scope.invalidate(priceNegotiationProvider(subjectMemberId));
              await readDeal(scope);
              refresh();
            },
          ),
        _serviceField(refresh),
        _quantityRow(context, refresh),
        AppTextField(
          key: ValueKey('consumption-sheet-period-label-$subjectMemberId'),
          controller: fields['consumptionPeriod'],
          fieldKey: 'consumptionPeriod',
          label: l10n.consumptionPeriodLabel,
        ),
      ],
    );
  }

  /// Files the entry once: null when it is filed, else the problem, said
  /// under its field when the rules name one.
  Future<String?> _submit(WidgetRef scope, String period) async {
    refused = const {};
    final unit = unitOf(service);
    if (unit == null) return l10n.readStateFailed;
    var outcome = ConsumptionOutcome.filed;
    final problem = await guardSave(
      domain: 'money',
      message: 'record service charge failed',
      action: () async => outcome = await scope.read(consumptionsProvider).record(
        workspaceId: workspaceId,
        subjectMemberId: subjectMemberId,
        service: service,
        quantity: quantity,
        period: period,
        shown: (requestId: _intent.idFor('${service.id}|$quantity|$period|$unit'), unitCents: unit),
      ),
      problem: (e) {
        if (changedUnitPrice(e) case final applies?) {
          _answered[service.id] = applies;
          return l10n.consumptionRefusedPrice(currency.formatMinor(applies));
        }
        return guardedFailureText(l10n, e, otherwise: causeUnknown(l10n, l10n.kitCommitFailed));
      },
    );
    if (problem != null) return problem;
    // A refusal the rules reached on the way (the shelf emptied meanwhile)
    // is said under its field, never swallowed.
    refused = _refusalFields(l10n, outcome);
    if (refused.isNotEmpty) return refused.values.first;
    scope.invalidate(eventsProvider);
    return null;
  }

  Widget _serviceField(VoidCallback refresh) => AppDropdownField<ServiceItem>(
    // #731 — labels grew a stock suffix; never let them clip.
    key: ValueKey('consumption-sheet-service-$subjectMemberId'),
    fieldKey: 'consumptionService',
    value: service,
    label: l10n.eventTypeServiceCharge,
    items: [
      for (final item in services)
        (item, _serviceLabel(l10n, item, switch (unitOf(item)) {
          final unit? => currency.formatMinor(unit),
          null => null,
        })),
    ],
    // #731 — an empty shelf cannot be consumed.
    isEnabled: (item) => servesQuantity(item, 1),
    onChanged: (v) {
      service = v ?? service;
      refresh();
    },
  );

  Widget _quantityRow(BuildContext context, VoidCallback refresh) => Row(
    children: [
      Expanded(child: Text(l10n.purchasesQuantity)),
      IconButton(
        key: ValueKey('consumption-sheet-a11y-decrease-$subjectMemberId'),
        tooltip: l10n.a11yDecrease,
        icon: const Icon(Icons.remove),
        onPressed: quantity <= 1
            ? null
            : () {
                quantity--;
                refresh();
              },
      ),
      Text('$quantity', style: Theme.of(context).textTheme.titleMedium),
      IconButton(
        key: ValueKey('consumption-sheet-a11y-increase-$subjectMemberId'),
        tooltip: l10n.a11yIncrease,
        icon: const Icon(Icons.add),
        onPressed: quantity >= 999
            ? null
            : () {
                quantity++;
                refresh();
              },
      ),
    ],
  );
}

/// The fields a refusal of the rules names, with its sentence; empty when
/// the consumption is filed (#1449: the rules are record_consumption's).
FieldErrors _refusalFields(AppLocalizations l10n, ConsumptionOutcome outcome) =>
    switch (outcome) {
      ConsumptionOutcome.filed => const {},
      ConsumptionOutcome.insufficientStock => {
        'consumptionService': l10n.consumptionRefusedStock,
      },
      ConsumptionOutcome.serviceInactive => {
        'consumptionService': l10n.consumptionRefusedInactive,
      },
      ConsumptionOutcome.quantityOutOfRange => {
        'consumptionService': l10n.consumptionRefusedQuantity,
      },
      ConsumptionOutcome.periodNotAMonth => {
        'consumptionPeriod': l10n.consumptionRefusedPeriod,
      },
    };

/// A service in the picker: its name, then its price (when it could be
/// read) and what is left of it (#3767: the separators are messages, not
/// literals).
String _serviceLabel(AppLocalizations l10n, ServiceItem item, String? price) {
  final facts = [
    ?price,
    if (item.stock == 0)
      l10n.serviceOutOfStock
    else if (item.stock != null)
      l10n.serviceStockCount(item.stock!),
  ];
  return facts.isEmpty
      ? item.name
      : l10n.titleDashDetail(item.name, factLine(l10n, facts));
}
