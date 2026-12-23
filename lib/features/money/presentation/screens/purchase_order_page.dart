// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3608 — the purchase order as a long task: a page of its own with an
// address (`/money/purchase-orders/new`, `/money/purchase-orders/<id>/edit`).
// The form is in its column and the order's totals are beside it, following
// what is typed; below the expanded window class the totals come after the
// fields and the Save button stays in view. The server decides what is saved;
// a refusal keeps the page open with every entry, and a retry of the same
// entries sends the same request id, so it never saves twice.
import 'dart:async';

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart'
    show Supplier;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/long_task_page.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/purchase_order_commands.dart';
import '../../domain/purchase_order.dart';
import '../../providers/money_providers.dart';
import '../../providers/purchase_order_providers.dart';
import '../../providers/supplier_providers.dart';
import '../widgets/purchase_order_form.dart';
import '../widgets/supplier_order_defaults.dart';
import 'money_view_data.dart';

/// Where the page goes when it is closed with nothing behind it.
const String _ordersAddress = '/money/purchase-orders';

/// The page of a new order, or of the draft [orderId].
class PurchaseOrderPage extends ConsumerStatefulWidget {
  const PurchaseOrderPage({this.orderId, super.key});

  /// The draft to edit; null starts a new order.
  final String? orderId;

  @override
  ConsumerState<PurchaseOrderPage> createState() => _PurchaseOrderPageState();
}

class _PurchaseOrderPageState extends ConsumerState<PurchaseOrderPage> {
  /// The form, made once its data has arrived and kept for the page's life:
  /// a refresh of the orders behind it (a save invalidates them) never
  /// replaces what was typed.
  PurchaseOrderForm? _form;
  var _suppliers = const <Supplier>[];

  /// The draft is gone, or no longer a draft: back to the list.
  void _leave() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) context.go(_ordersAddress);
  });

  /// Lets the open form follow recording as it is now, [filming] or not: the names in the supplier picker and the
  /// contact the order goes to are those the pages show, the address that is saved stays the true one.
  void _followRecording(String workspaceId, {required bool filming}) {
    final form = _form;
    if (form == null) return;
    setState(() {
      form.starts.follow(form.fields, filming: filming);
      form.recipientFrom = null;
      // the true names leave the page at once, the choice stays by its id; a read that fails leaves them hidden
      if (filming) _suppliers = [for (final s in _suppliers) Supplier(id: s.id, number: s.number, name: '')];
    });
    unawaited(_nameSuppliers(workspaceId, filming: filming));
    unawaited(_nameContact(workspaceId, form, filming: filming));
  }

  /// Whether what was read while the app was [filming], or not, is still what the page shows.
  bool _stillShows({required bool filming}) => mounted && ref.read(recordingPrivacyProvider) == filming;

  /// Puts the suppliers as the pages show them now into the picker.
  Future<void> _nameSuppliers(String workspaceId, {required bool filming}) async {
    try {
      final suppliers = await ref.read(suppliersProvider(workspaceId).future);
      if (!_stillShows(filming: filming)) return;
      setState(() {
        _suppliers = [
          for (final s in suppliers)
            if (s.isActive) s,
        ];
      });
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the suppliers of the open order were not read', error: e, stackTrace: st);
    }
  }

  /// Names the contact behind the address [form] was given, as the pages show it now; an address that is not the
  /// preferred contact's names nobody and stays hidden while filming.
  Future<void> _nameContact(String workspaceId, PurchaseOrderForm form, {required bool filming}) async {
    final given = form.starts.given;
    if (given == null || !MoneyViewData.gates(ref).supplierContactsOn) return;
    try {
      final sent = await SupplierOrderDefaults.read(ref, workspaceId, given.supplierId);
      if (!mounted || sent.email != given.sent) return;
      final contact = await SupplierOrderDefaults.shownContact(ref, workspaceId, given.supplierId);
      // another supplier may have been chosen while this was read
      if (contact == null || !_stillShows(filming: filming) || form.starts.given != given) return;
      setState(() {
        form.starts.standInFor(contact, form.fields);
        form.recipientFrom = contact.name;
      });
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the contact of the open order was not read', error: e, stackTrace: st);
    }
  }

  @override
  void dispose() {
    _form?.dispose();
    super.dispose();
  }

  /// The page while its data is on the way: its bar and a spinner. A key of
  /// its own, so the loaded page starts afresh and focus goes to its field.
  /// [form] stands in for it: the failure with Try again when a read failed.
  Widget _waiting(String title, [Widget form = const LoadingView()]) => LongTaskPage(
    key: const ValueKey('purchase-order-loading'),
    title: title,
    fallbackAddress: _ordersAddress,
    form: form,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final title = widget.orderId == null
        ? l10n.purchaseOrderNew
        : l10n.purchaseOrderEdit;
    final workspaceId = MoneyViewData.gates(ref).workspace?.id;
    if (workspaceId == null) return _waiting(title);
    ref.listen(recordingPrivacyProvider, (_, filming) => _followRecording(workspaceId, filming: filming));
    if (_form == null) {
      final suppliers = ref.watch(suppliersProvider(workspaceId));
      final items = ref.watch(servicesProvider);
      final orders = widget.orderId == null
          ? null
          : ref.watch(purchaseOrdersProvider(workspaceId));
      // The form copies these lists for the page's life: only this business's
      // own are taken, never the ones of the business just left.
      final standIn = ReadsAnswer.settled([suppliers, items, ?orders]).standIn(
        onRetry: () => ref
          ..invalidate(suppliersProvider(workspaceId))
          ..invalidate(servicesProvider)
          ..invalidate(purchaseOrdersProvider(workspaceId)),
      );
      if (standIn != null) return _waiting(title, standIn);
      PurchaseOrder? order;
      if (widget.orderId != null) {
        order = orders!.requireValue.where((o) => o.id == widget.orderId).firstOrNull;
        // a filmed order is only read: the form would save what it shows
        if (order == null || order.state != PurchaseOrderState.draft || ref.read(recordingPrivacyProvider)) {
          _leave();
          return _waiting(title);
        }
      }
      _suppliers = [
        for (final s in suppliers.requireValue)
          if (s.isActive) s,
      ];
      final format = appFormatOf(context);
      _form = PurchaseOrderForm(
        order,
        items.requireValue,
        order?.currency ?? format.currencyCode,
        format.locale,
        workspaceId: workspaceId,
      );
    }
    final form = _form!;
    final locale = appFormatOf(context).locale;
    final summary = form.summary(l10n);
    return LongTaskPage(
      key: const ValueKey('purchase-order-form'),
      title: title,
      fallbackAddress: _ordersAddress,
      summary: summary,
      form: AppFormSheet(
        title: title,
        submitLabel: l10n.purchaseOrderSave,
        submitKey: const ValueKey('purchase-order-save'),
        summary: summary,
        validate: () => form.errors(l10n, locale),
        onSubmit: () async {
          final draft = form.draft(locale);
          final requestId = form.requestFor(draft);
          final ok = await runGuarded(
            context,
            domain: 'money',
            message: 'purchase order save failed',
            requestId: requestId,
            errorText: l10n.purchaseOrderRefused,
            action: () async {
              await ref
                  .read(purchaseOrderCommandsProvider)
                  .save(workspaceId, requestId, draft);
            },
          );
          return ok ? null : l10n.purchaseOrderRefused;
        },
        builder: (context, refresh) =>
            form.build(context, ref, l10n, _suppliers, refresh),
      ),
    );
  }
}
