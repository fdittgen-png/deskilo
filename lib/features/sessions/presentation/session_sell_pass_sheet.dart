// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sale of a pass at the desk, before any booking: the client first, unless the sale was opened from one, then the
// product with its price and what it gives. The product missing can be made from here by whoever may make one. The
// sale writes an invoice: refused while the invoices to customers are switched off, whoever may switch them on is shown
// the page; refused for what the invoice lacks, it names the facts and where they are entered. Whoever manages the billing may sell it valid at once and paid later, saying why. An answer that was lost is
// asked for again by the same button, and the pass is sold once.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/server_answer_text.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_choice_controls.dart' show AppChoice, AppChoiceChips, AppSwitchRow;
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/application/refused_invoice.dart';
import '../../money/domain/passes_by_activity.dart';
import '../../money/presentation/widgets/pass_group_heading.dart';
import '../../money/presentation/widgets/refused_invoice_notice.dart';
import '../../money/providers/service_category_providers.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/business_date_provider.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider, myPermissionsProvider;
import '../application/session_refusal_reads.dart' show saleNeedsInvoices;
import '../domain/class_price.dart';
import '../domain/membership_month.dart';
import '../domain/session_desk_customers.dart';
import '../domain/session_desk_tasks.dart';
import '../providers/session_desk_customer_providers.dart';
import '../providers/session_holding_providers.dart';
import '../providers/session_product_providers.dart';
import '../providers/session_product_vat_providers.dart';
import 'class_price_words.dart';
import 'session_client_picker.dart';
import 'session_product_sheet.dart';
import 'session_product_words.dart';
import 'session_subscription_words.dart';

/// Opens the sale in [workspaceId], to [customer] when it was opened from one; true when a pass was sold.
Future<bool> showSellPassSheet(BuildContext context, {required String workspaceId, DeskCustomer? customer}) async =>
    await showTask<bool>(
      context,
      size: TaskSize.standard,
      builder: (_) => _SellPassSheet(workspaceId: workspaceId, customer: customer),
    ) ??
    false;

/// The price of [p] as its invoice will say it, and what it gives: "€120.00 incl. VAT 20% · 10 sessions, valid 180 days".
String _productOffer(AppLocalizations l10n, AppFormat format, SessionProduct p, SessionProductVat vat) => [
  sessionProductPriceText(
    l10n,
    p,
    classAmountText(
      l10n,
      format,
      ClassPrice(
        sessionId: '',
        priceMinor: p.priceMinor,
        currency: p.currency,
        vatCharged: vat.charged,
        vatPercent: vat.percentOf(p.catalogueItemId),
      ),
    ),
  ),
  sessionProductLineTerms(l10n, p),
].join(' · ');

/// The field of the reason why a pass is paid later, by the key its problem is shown under.
const _creditReasonField = 'credit-reason';

/// The sale's form: the client, then the product.
class _SellPassSheet extends ConsumerStatefulWidget {
  const _SellPassSheet({required this.workspaceId, this.customer});

  final String workspaceId;

  /// Who buys, when the sale was opened from them; null asks for the client first.
  final DeskCustomer? customer;

  @override
  ConsumerState<_SellPassSheet> createState() => _SellPassSheetState();
}

class _SellPassSheetState extends ConsumerState<_SellPassSheet> {
  final _picker = ClientPickerController();
  final _fields = FormControllers({_creditReasonField: ''});
  String? _product;

  /// The pass is to be valid at once and paid later, as chosen here; [_onCredit] says whether the sale is one.
  bool _paidLater = false;

  /// The business's day when the sale was opened: the days said on the sheet are those the sale is sent with.
  late final DateTime _today = ref.read(businessDateOfProvider)(ref.read(clockProvider).now());

  /// A membership asked every month is to start on the first of the next month, as chosen here; [_laterStart] is that day.
  bool _fromNextMonth = false;

  /// The sale was refused because the business writes no invoices to customers.
  bool _invoicesOff = false;

  /// What the invoice of the sale was refused for; empty while nothing was.
  List<String> _lacking = const [];

  @override
  void dispose() {
    _picker.dispose();
    _fields.dispose();
    super.dispose();
  }

  /// The products on sale, by name; null while they are read.
  List<SessionProduct>? get _onSale =>
      ref.read(sessionProductsProvider(widget.workspaceId)).settled?.where((p) => p.active).toList();

  /// The product to sell: the one chosen, or the only one there is.
  String? get _chosen {
    final sold = _onSale ?? const []; // empty-ok: nothing is chosen before the products are read
    if (sold.any((p) => p.id == _product)) return _product;
    return sold.length == 1 ? sold.single.id : null;
  }

  /// Whether the product to sell is asked every month, so that its start is chosen and its first month explained.
  bool get _monthly => (_onSale ?? const []).any((p) => p.id == _chosen && p.monthly); // empty-ok: nothing is chosen before the read

  /// The first of the next month when the membership is to start then; null for a sale that starts today.
  DateTime? get _laterStart => _monthly && _fromNextMonth ? nextMonthStartOf(_today) : null;

  /// Whether a pass paid later is offered: to whoever manages the billing, for a product that has a price.
  bool get _offersCredit =>
      ref.read(myPermissionsProvider).contains(WorkspacePermission.manageBilling) &&
      (_onSale ?? const []).any((p) => p.id == _chosen && p.priceMinor > 0); // empty-ok: nothing is chosen before the read

  /// Whether this sale is one whose pass is valid at once and paid later.
  bool get _onCredit => _paidLater && _offersCredit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final products = ref.watch(sessionProductsProvider(widget.workspaceId));
    final held = ref.watch(myPermissionsProvider);
    return AppFormSheet(
      title: l10n.deskTaskSell,
      submitLabel: l10n.deskTaskSell,
      submitKey: const ValueKey('desk-task-sell-submit'),
      validate: () => {
        if (widget.customer == null && _picker.chosen == null) 'client': l10n.sessionSaleClientNeeded,
        if (_chosen == null) 'choice': l10n.deskTaskProductMissing,
        if (_onCredit)
          _creditReasonField: ?switch (deskReasonProblem(_fields[_creditReasonField].text)) {
            null => null,
            DeskTaskProblem.reasonTooLong => l10n.deskTaskReasonTooLong(deskTaskReasonMax),
            _ => l10n.deskTaskReasonMissing,
          },
      },
      onSubmit: _sell,
      builder: (context, refresh) => [
        Text(_note(l10n)),
        const FormGap(),
        if (widget.customer case final customer?)
          Text(customer.name, style: Theme.of(context).textTheme.titleMedium)
        else ...[
          SessionClientPicker(workspaceId: widget.workspaceId, controller: _picker, offersNew: false),
          Text(l10n.sessionSaleNewClientNote, style: Theme.of(context).textTheme.bodySmall),
        ],
        const FormGap(),
        AsyncReadBody<List<SessionProduct>>.part(
          value: products,
          onRetry: () => ref.invalidate(sessionProductsProvider(widget.workspaceId)),
          data: (all) => _productField(l10n, [for (final p in all) if (p.active) p], refresh),
        ),
        if (held.contains(WorkspacePermission.manageServices))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('sell-pass-new-product'),
              icon: const Icon(Icons.add),
              label: Text(l10n.sessionProductNew),
              onPressed: _newProduct,
            ),
          ),
        if (_monthly) ..._startFields(l10n, refresh),
        if (_offersCredit) ..._creditFields(l10n, refresh),
        if (_invoicesOff && held.contains(WorkspacePermission.manageConfiguration))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const ValueKey('sell-pass-open-features'),
              onPressed: () => context.push(Routes.features),
              child: Text(l10n.sessionSaleOpenFeatures),
            ),
          ),
        RefusedInvoiceNotice(
          missing: _lacking,
          onFilled: () => setState(() => _lacking = const []),
        ),
      ],
    );
  }

  /// What the sale writes and from when the pass counts.
  String _note(AppLocalizations l10n) => switch (_laterStart) {
    _ when !_onCredit => l10n.deskTaskSellNote,
    final start? => l10n.sellPassPaidLaterFromNote(appFormatOf(context).calendarDay(start)),
    null => l10n.sellPassPaidLaterNote,
  };

  /// The choice among [sold], each with its price and what it gives, under the activity it is for; said so when nothing is
  /// on sale.
  Widget _productField(AppLocalizations l10n, List<SessionProduct> sold, VoidCallback refresh) {
    if (sold.isEmpty) return Text(l10n.sessionProductsEmpty, key: const ValueKey('sell-pass-no-product'));
    final format = appFormatOf(context);
    final vat = ref.watch(sessionProductVatProvider);
    final offers = {for (final p in sold) p.id: _productOffer(l10n, format, p, vat)};
    final groups = passesByActivity(
      sold,
      ref.watch(serviceCategoriesProvider(widget.workspaceId)).settled,
      (p) => p.categoryIds,
    );
    final headings = {
      for (final group in groups)
        group.passes.first.id: ?passGroupTitle(l10n, group),
    };
    return AppDropdownField<String>(
      key: const ValueKey('desk-task-sell-choice'),
      fieldKey: 'choice',
      label: l10n.deskTaskProduct,
      value: _chosen,
      items: [
        for (final group in groups)
          for (final p in group.passes) (p.id, p.name),
      ],
      headingBefore: (id) => switch (headings[id]) {
        final title? => PassGroupHeading(title),
        null => null,
      },
      details: (id) => offers[id],
      // the closed field names the product alone, so what it costs stands under it
      helper: offers[_chosen],
      itemKey: (id) => ValueKey('desk-task-choice-$id'),
      onChanged: (id) {
        _product = id;
        refresh();
      },
    );
  }

  /// The choice of the first day of a membership asked every month, and which days its first price covers.
  List<Widget> _startFields(AppLocalizations l10n, VoidCallback refresh) {
    final format = appFormatOf(context);
    return [
      Text(l10n.sellMembershipStart, style: Theme.of(context).textTheme.titleSmall),
      const FormGap.small(),
      AppChoiceChips<bool>(
        key: const ValueKey('sell-pass-start'),
        choices: [
          AppChoice(value: false, label: l10n.sellMembershipFromToday, key: const ValueKey('sell-pass-start-today')),
          AppChoice(
            value: true,
            label: l10n.sellMembershipFromNext(format.calendarDay(nextMonthStartOf(_today))),
            key: const ValueKey('sell-pass-start-next'),
          ),
        ],
        selected: _fromNextMonth,
        onSelected: (next) {
          _fromNextMonth = next;
          refresh();
        },
      ),
      const FormGap.small(),
      Text(
        membershipFirstPriceText(l10n, format, _laterStart ?? _today),
        key: const ValueKey('sell-pass-first-month'),
      ),
      const FormGap(),
    ];
  }

  /// The choice that the pass is valid at once and paid later, with its reason while it is chosen; what was typed stays
  /// when the choice is taken back.
  List<Widget> _creditFields(AppLocalizations l10n, VoidCallback refresh) => [
    AppSwitchRow(
      key: const ValueKey('sell-pass-paid-later'),
      title: switch (_laterStart) {
        final start? => l10n.sellPassPaidLaterFrom(appFormatOf(context).calendarDay(start)),
        null => l10n.sellPassPaidLater,
      },
      value: _paidLater,
      onChanged: (on) {
        _paidLater = on;
        refresh();
      },
    ),
    if (_paidLater) ...[
      // under the line, not in it: with large text on a phone the line would not fit what is seen of the form
      Text(
        switch (_laterStart) {
          final start? => l10n.sellPassPaidLaterFromHint(appFormatOf(context).calendarDay(start)),
          null => l10n.sellPassPaidLaterHint,
        },
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const FormGap(),
      AppTextField(
        key: const ValueKey('sell-pass-credit-reason'),
        controller: _fields[_creditReasonField],
        fieldKey: _creditReasonField,
        label: l10n.deskTaskReason,
        maxLength: deskTaskReasonMax,
        textCapitalization: TextCapitalization.sentences,
      ),
    ],
  ];

  /// Makes a product without leaving the sale, and chooses it.
  Future<void> _newProduct() async {
    final before = {for (final p in _onSale ?? const <SessionProduct>[]) p.id}; // empty-ok: then the first new one is chosen
    final currency = ref.read(currentWorkspaceProvider).settled?.currencyCode;
    if (currency == null) return;
    await SessionProductSheet.open(context, ref, widget.workspaceId, currency, null);
    if (!mounted) return;
    final now = await ref.read(sessionProductsProvider(widget.workspaceId).future);
    final made = now.where((p) => p.active && !before.contains(p.id)).firstOrNull;
    if (mounted && made != null) setState(() => _product = made.id);
  }

  /// Sells the product to the client; null when it is sold, else why not.
  Future<String?> _sell() async {
    final l10n = context.l10n;
    final buyer = switch (widget.customer) {
      final c? => (id: c.memberId, name: c.name),
      null => switch (_picker.chosen) {
        final c? => (id: c.memberId, name: c.name),
        null => null,
      },
    };
    final product = _chosen;
    if (buyer == null || product == null) return l10n.sessionSaleClientNeeded;
    final error = await ref.read(deskTaskCommandsProvider).send(widget.workspaceId, (
      task: DeskTask.sell,
      memberId: buyer.id,
      choice: product,
      reason: _onCredit ? _fields[_creditReasonField].text : '',
      from: _laterStart,
      to: null,
    ));
    if (!mounted) return null;
    if (error != null) {
      setState(() {
        _invoicesOff = saleNeedsInvoices(error);
        _lacking = invoiceFactsMissingIn(error);
      });
      if (_lacking.isNotEmpty) return l10n.invoiceEssentialsRefused;
      return serverAnswerText(l10n, error) ?? knownRefusalText(l10n, error) ?? l10n.sessionSaveFailed;
    }
    ref
      ..invalidate(deskCustomersProvider(widget.workspaceId))
      ..invalidate(memberSessionHoldingsProvider((workspaceId: widget.workspaceId, memberId: buyer.id)));
    // the sale is a bill too: the money pages open behind this sheet show it
    unawaited(savedTo(ref, const ['invoices', 'ledger_entries']));
    AppSnack.success(context, l10n.deskTaskSold(buyer.name), replace: true);
    return null;
  }
}
