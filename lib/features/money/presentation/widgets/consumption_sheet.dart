// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/problem_report.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/fact_line.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/item_price.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/read_task.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/providers/event_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/record_consumption.dart';
import '../../domain/price_negotiation.dart';
import '../../domain/service_item.dart';
import '../../providers/charge_bill_providers.dart';
import '../../providers/money_providers.dart';
import 'month_stepper.dart';

/// Records consumed services onto the monthly bill (#129, ADR 0008): pick an ACTIVE service and a quantity (1–999);
/// the month is the running one until another is picked. Submitting creates a PENDING service_charge event: nothing hits
/// the ledger until the other side confirms.
///
/// The sheet stands on the tap and fills in when the services and the deal are read. No service is chosen for the
/// person, and the button names the amount that is filed.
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
  final dealsOn = ref.read(priceNegotiationsOnProvider);
  final title = subjectName == null ? l10n.consumptionAdd : l10n.consumptionAddForMember(subjectName);
  String? period;
  final filed = await showReadTask<bool>(
    context,
    size: TaskSize.standard,
    title: title,
    ownFrame: true,
    reads: [servicesProvider, if (dealsOn) priceNegotiationProvider(subjectMemberId)],
    builder: (context, ref) => _ConsumptionForm(
      title: title,
      workspaceId: workspace.id,
      subjectMemberId: subjectMemberId,
      services: consumptionChoices(ref.read(servicesProvider).requireValue),
      deal: dealsOn ? ref.read(priceNegotiationProvider(subjectMemberId)).requireValue : null,
      dealsOn: dealsOn,
      currency: appFormatOf(context).moneyIn(workspace.currencyCode),
      today: ref.read(clockProvider).now(),
      onFiled: (month) => period = month,
    ),
  );
  if (!(filed ?? false) || !context.mounted) return;
  final billed = await _billAfterSaving(ref, workspace.id, subjectMemberId, period);
  if (!context.mounted) return;
  AppSnack.success(
    context,
    billed == null || !billed.goesOn
        ? l10n.consumptionRecorded
        : _chargeGoesOnText(l10n, appFormatOf(context), billed, saved: true),
  );
}

/// The month whose bill takes what was just filed for [period], asked again after the saving; null when it cannot be
/// read: the entry is filed all the same.
Future<ChargeMonth?> _billAfterSaving(WidgetRef ref, String workspaceId, String memberId, String? period) async {
  if (period == null) return null;
  try {
    return await ref.read(chargeBillPortProvider).monthOf(workspaceId, memberId: memberId, period: period);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'the month of the bill was not read', error: e, stackTrace: st);
    return null;
  }
}

/// One open consumption sheet, over what was read for it: the services offered and the subject's deal.
class _ConsumptionForm extends ConsumerStatefulWidget {
  const _ConsumptionForm({
    required this.title,
    required this.workspaceId,
    required this.subjectMemberId,
    required this.services,
    required this.deal,
    required this.dealsOn,
    required this.currency,
    required this.today,
    required this.onFiled,
  });

  final String title;
  final String workspaceId;
  final String subjectMemberId;
  final List<ServiceItem> services;
  final PriceNegotiation? deal;

  /// #5248 — whether Price negotiations is on: off, no deal is read or applied.
  final bool dealsOn;
  final MoneyFormat currency;
  final DateTime today;

  /// Told the month 'yyyy-MM' the entry was filed for.
  final ValueChanged<String> onFiled;

  @override
  ConsumerState<_ConsumptionForm> createState() => _ConsumptionFormState();
}

/// What was entered, and the request id of the entry.
class _ConsumptionFormState extends ConsumerState<_ConsumptionForm> {
  final _intent = SameIntent();

  /// The unit price the server answered when it was not the one shown.
  final _answered = <String, int>{};

  ServiceItem? _service;
  int _quantity = 1;
  FieldErrors _refused = const {};

  /// The first day of the month billed, and whether the arrows to change it show.
  late DateTime _month = _thisMonth;
  bool _picksMonth = false;

  DateTime get _thisMonth => DateTime(widget.today.year, widget.today.month);

  /// The unit price of [item]: the one the server answered last, else the deal's, else the catalogue's.
  int _unitOf(ServiceItem item) =>
      _answered[item.id] ?? serviceUnitPrice(item, widget.deal, today: widget.today, dealsOn: widget.dealsOn);

  /// Takes [change] and shows it, in the fields and on the button.
  void _enter(VoidCallback refresh, VoidCallback change) {
    setState(change);
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final service = _service;
    final none = widget.services.isEmpty;
    return AppFormSheet(
      title: widget.title,
      submitLabel: none
          ? null
          : service == null
          ? l10n.consumptionChooseService
          : l10n.consumptionAddFor(widget.currency.formatMinor(_unitOf(service) * _quantity)),
      submitWaits: service == null,
      submitKey: const ValueKey('consumption-submit'),
      validate: () => service == null
          ? const {}
          : _refusalFields(l10n, consumptionOutcome(service: service, quantity: _quantity, period: currentPeriod(_month))),
      refusedFields: () => _refused,
      onSubmit: () => _submit(l10n, service!),
      builder: (context, refresh) => none
          ? [Text(l10n.consumptionNoServices, key: const ValueKey('consumption-no-services'))]
          : [_serviceField(l10n, refresh), _quantityRow(l10n, refresh), _monthLine(l10n, refresh), _billLine(l10n)],
    );
  }

  /// Files the entry once: null when it is filed, else the problem, said
  /// under its field when the rules name one.
  Future<String?> _submit(AppLocalizations l10n, ServiceItem service) async {
    _refused = const {};
    final unit = _unitOf(service);
    final period = currentPeriod(_month);
    var outcome = ConsumptionOutcome.filed;
    final requestId = _intent.idFor('${service.id}|$_quantity|$period|$unit');
    final problem = await guardSave(
      domain: 'money',
      message: 'record service charge failed',
      requestId: requestId,
      action: () async => outcome = await ref.read(consumptionsProvider).record(
        workspaceId: widget.workspaceId,
        subjectMemberId: widget.subjectMemberId,
        service: service,
        quantity: _quantity,
        period: period,
        shown: (requestId: requestId, unitCents: unit),
      ),
      problem: (e) {
        if (changedUnitPrice(e) case final applies?) {
          if (mounted) setState(() => _answered[service.id] = applies);
          return l10n.consumptionRefusedPrice(widget.currency.formatMinor(applies));
        }
        return guardedFailureText(l10n, e, otherwise: causeUnknown(l10n, l10n.kitCommitFailed));
      },
    );
    if (problem != null) return problem;
    // A refusal the rules reached on the way (the shelf emptied meanwhile)
    // is said under its field, never swallowed.
    _refused = _refusalFields(l10n, outcome);
    if (_refused.isNotEmpty) return _refused.values.first;
    widget.onFiled(period);
    if (mounted) ref.invalidate(eventsProvider);
    return null;
  }

  /// The month whose bill takes the entry, said only when the server answers that the month chosen is billed already.
  /// While it is asked, or when the answer cannot be read, nothing is said of a month.
  Widget _billLine(AppLocalizations l10n) => Consumer(
    builder: (context, ref, _) {
      final month = ref.watch(chargeMonthProvider((
        workspaceId: widget.workspaceId,
        memberId: widget.subjectMemberId,
        period: currentPeriod(_month),
      ))).settled;
      if (month == null || !month.goesOn) return const SizedBox.shrink();
      return QuietLine(
        _chargeGoesOnText(l10n, appFormatOf(context), month),
        key: const ValueKey('consumption-billed-already'),
        icon: Icons.info_outline,
      );
    },
  );

  Widget _serviceField(AppLocalizations l10n, VoidCallback refresh) => AppDropdownField<ServiceItem>(
    // #731 — labels grew a stock suffix; never let them clip.
    key: ValueKey('consumption-sheet-service-${widget.subjectMemberId}'),
    fieldKey: 'consumptionService',
    value: _service,
    hint: l10n.consumptionChooseService,
    label: l10n.eventTypeServiceCharge,
    items: [
      for (final item in widget.services) (item, _serviceLabel(l10n, item, ItemPrice.cell(l10n, _unitOf(item), widget.currency.formatMinor))),
    ],
    // #731 — an empty shelf cannot be consumed.
    isEnabled: (item) => servesQuantity(item, 1),
    onChanged: (v) => _enter(refresh, () => _service = v ?? _service),
  );

  Widget _quantityRow(AppLocalizations l10n, VoidCallback refresh) => Row(
    children: [
      Expanded(child: Text(l10n.purchasesQuantity)),
      IconButton(
        key: ValueKey('consumption-sheet-a11y-decrease-${widget.subjectMemberId}'),
        tooltip: l10n.a11yDecrease,
        icon: const Icon(Icons.remove),
        onPressed: _quantity <= 1 ? null : () => _enter(refresh, () => _quantity--),
      ),
      Text('$_quantity', style: Theme.of(context).textTheme.titleMedium),
      IconButton(
        key: ValueKey('consumption-sheet-a11y-increase-${widget.subjectMemberId}'),
        tooltip: l10n.a11yIncrease,
        icon: const Icon(Icons.add),
        onPressed: _quantity >= 999 ? null : () => _enter(refresh, () => _quantity++),
      ),
    ],
  );

  /// The month billed as a line; the arrows to change it only once another month is asked for. Forward ends at the
  /// running month: nothing was consumed in one that has not begun.
  Widget _monthLine(AppLocalizations l10n, VoidCallback refresh) => _picksMonth
      ? MonthStepper(
          month: _month,
          isLatest: !_month.isBefore(_thisMonth),
          onShift: (by) => _enter(refresh, () => _month = DateTime(_month.year, _month.month + by)),
          previousKey: const ValueKey('consumption-month-previous'),
          nextKey: const ValueKey('consumption-month-next'),
        )
      : Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              l10n.labelWithValue(l10n.reserveMonthView, appFormatOf(context).dates(DateShape.monthYear).format(_month)),
              key: const ValueKey('consumption-month'),
            ),
            TextButton(
              key: const ValueKey('consumption-other-month'),
              onPressed: () => _enter(refresh, () => _picksMonth = true),
              child: Text(l10n.consumptionOtherMonth),
            ),
          ],
        );
}

/// That the month asked for is billed already, and which bill takes the charge.
/// [saved] says it of what was filed just now.
String _chargeGoesOnText(AppLocalizations l10n, AppFormat format, ChargeMonth month, {bool saved = false}) {
  String named(String period) => format.dates(DateShape.monthYear).format(DateTime.parse('$period-01'));
  final asked = named(month.period), next = named(month.billPeriod);
  return saved ? l10n.consumptionRecordedLaterBill(asked, next) : l10n.consumptionBilledAlready(asked, next);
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

/// A service in the picker: its name, then its price and what is left of it (#3767: the separators are messages, not
/// literals).
String _serviceLabel(AppLocalizations l10n, ServiceItem item, String price) {
  final facts = [
    price,
    if (item.stock == 0)
      l10n.serviceOutOfStock
    else if (item.stock != null)
      l10n.serviceStockCount(item.stock!),
  ];
  return l10n.titleDashDetail(item.name, factLine(l10n, facts));
}
