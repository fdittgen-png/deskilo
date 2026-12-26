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
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/server_answer_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/long_task_page.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/purchase_order_commands.dart';
import '../../domain/purchase.dart' show purchaseManagePermission;
import '../../domain/purchase_order.dart';
import '../../providers/agreed_articles_provider.dart';
import '../../providers/money_providers.dart';
import '../../providers/purchase_order_providers.dart';
import '../../providers/supplier_providers.dart';
import '../widgets/purchase_order_fields.dart';
import '../widgets/purchase_order_form.dart';
import '../widgets/purchase_order_project.dart';
import '../widgets/purchase_order_refusals.dart';
import '../widgets/purchase_order_totals.dart';
import '../widgets/remember_agreed_articles.dart';
import '../widgets/supplier_order_defaults.dart';
import 'money_view_data.dart';

/// Where the page goes when it is closed with nothing behind it.
const String _ordersAddress = '/money/purchase-orders';

/// The page of a new order, to [supplierId] and for [projectId] when they are named, or of the draft [orderId].
class PurchaseOrderPage extends ConsumerStatefulWidget {
  const PurchaseOrderPage({this.orderId, this.supplierId, this.projectId, super.key});

  /// The draft to edit; null starts a new order.
  final String? orderId;

  /// The supplier a new order starts with; one the picker does not offer chooses nobody.
  final String? supplierId;

  /// The project a new order starts with, for who may choose one; the server refuses one it does not take.
  final String? projectId;

  @override
  ConsumerState<PurchaseOrderPage> createState() => _PurchaseOrderPageState();
}

class _PurchaseOrderPageState extends ConsumerState<PurchaseOrderPage> {
  /// The form, made once its data has arrived and kept for the page's life:
  /// a refresh of the orders behind it (a save invalidates them) never
  /// replaces what was typed.
  PurchaseOrderForm? _form;
  var _suppliers = const <Supplier>[];

  /// Why the server took the order of the last press not; null when it did, or when no press was refused.
  Object? _refusal;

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
      if (order != null) _readArticles(order.id);
      if (order == null) _startNew(_form!);
    }
    final form = _form!;
    final locale = appFormatOf(context).locale;
    final summary = PurchaseOrderTotals(form: form);
    return LongTaskPage(
      key: const ValueKey('purchase-order-form'),
      title: title,
      fallbackAddress: _ordersAddress,
      wideForm: true,
      summary: summary,
      form: AppFormSheet(
        title: title,
        submitLabel: l10n.purchaseOrderSave,
        submitKey: const ValueKey('purchase-order-save'),
        summary: summary,
        validate: () => form.errors(l10n, locale),
        refusedFields: () => _refusedFields(l10n),
        alternatives: [
          (
            label: l10n.purchaseOrderAlreadyHere,
            key: const ValueKey('purchase-order-here'),
            onSubmit: () => _saveAndSend(form, workspaceId, locale, alreadyHere: true),
          ),
          if (MoneyViewData.purchasePermissionNames(ref).contains(purchaseManagePermission))
            (
              label: l10n.purchaseOrderSaveSent,
              key: const ValueKey('purchase-order-save-sent'),
              onSubmit: () => _saveAndSend(form, workspaceId, locale),
            ),
        ],
        onSubmit: () async => await _save(form, workspaceId, locale) == null ? _refusedText(l10n) : null,
        builder: (context, refresh) {
          form.watch(ref);
          return [
            PurchaseOrderFields(
              form: form,
              suppliers: _suppliers,
              onNewSupplier: () => _nameSuppliers(workspaceId, filming: ref.read(recordingPrivacyProvider)),
              refresh: refresh,
            ),
          ];
        },
      ),
    );
  }

  /// Starts the new order of [form] with the project and the supplier the address names.
  void _startNew(PurchaseOrderForm form) {
    // without the field nobody could take the project off again
    if (mayReadOrderProjects(ref) && keepsOrderProject(ref)) form.project.id = widget.projectId;
    _startWith(widget.supplierId);
  }

  /// Chooses [supplierId] in the new order as a choice by hand does, once its form is shown.
  void _startWith(String? supplierId) {
    if (supplierId == null || !_suppliers.any((s) => s.id == supplierId)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final form = _form;
      if (!mounted || form == null || form.supplierId != null) return;
      unawaited(
        form.chooseSupplier(context, ref, supplierId, () {
          if (mounted) setState(() {});
        }),
      );
    });
  }

  /// Reads what the supplier's articles say of the lines of the stored order [orderId], once its form is shown.
  void _readArticles(String orderId) => WidgetsBinding.instance.addPostFrameCallback((_) async {
    final form = _form;
    if (!mounted || form == null) return;
    await form.readArticles(ref, ref.read(agreedArticlesProvider)[orderId]?.declined ?? const {});
    if (mounted) setState(() {});
  });

  /// Why a saved order was not marked as sent, in words that say what helps: an e-mail of it that has no outcome yet, a change
  /// made elsewhere, no connection, a missing right; else to press again.
  static String _whyNotSent(AppLocalizations l10n, Object refusal) => switch (NotSentReason.of(refusal)) {
    NotSentReason.mailUndecided => l10n.purchaseOrderSendDecideFirst,
    NotSentReason.changedMeanwhile => l10n.refusalChangedMeanwhile,
    null =>
      serverAnswerText(l10n, refusal) ??
          (isTransientNetworkFailure(refusal) ? l10n.errorOffline : knownRefusalText(l10n, refusal) ?? l10n.purchaseOrderSendAgain),
  };

  /// Saves the order as it is typed and keeps what is to be remembered of it until it is sent; null when it was refused, which is
  /// told.
  Future<PurchaseOrder?> _save(PurchaseOrderForm form, String workspaceId, String locale) async {
    final draft = form.draft(locale);
    final agreement = form.agreement(locale);
    final requestId = form.requestFor(draft);
    PurchaseOrder? saved;
    _refusal = null;
    await runGuarded(
      context,
      domain: 'money',
      message: 'purchase order save failed',
      requestId: requestId,
      errorText: context.l10n.purchaseOrderRefused,
      action: () async {
        try {
          saved = await ref.read(purchaseOrderCommandsProvider).save(workspaceId, requestId, draft);
        } on Object catch (e, st) {
          _refusal = e;
          Error.throwWithStackTrace(e, st);
        }
      },
    );
    if (saved case final order? when mounted) ref.read(agreedArticlesProvider.notifier).keep(order.id, agreement);
    return saved;
  }

  /// The problems of the last refusal under the fields it names.
  FieldErrors _refusedFields(AppLocalizations l10n) => switch (_refusal) {
    final refusal? => purchaseOrderRefusedFields(l10n, refusal),
    null => const {},
  };

  /// What the form says above its buttons when the server took the order not and names no field.
  String _refusedText(AppLocalizations l10n) => switch (_refusal) {
    final refusal? when purchaseOrderOvertaken(refusal) => l10n.refusalChangedMeanwhile,
    _ => l10n.purchaseOrderRefused,
  };

  /// The order is saved and marked as sent, without a mail, and its page follows; for goods that are [alreadyHere] that page opens
  /// the form of the delivery. Once the order is saved the person goes to its page whatever comes next, so it is never made a
  /// second time: a draft that was not marked as sent is marked there.
  Future<String?> _saveAndSend(PurchaseOrderForm form, String workspaceId, String locale, {bool alreadyHere = false}) async {
    final l10n = context.l10n;
    final router = GoRouter.of(context);
    final order = await _save(form, workspaceId, locale);
    if (order == null) return _refusedText(l10n);
    if (!mounted) return null;
    final requestId = newRequestId();
    Object? refusal;
    final sent = await runGuarded(
      context,
      domain: 'money',
      message: alreadyHere ? 'an order whose goods are here was not marked as sent' : 'an order just saved was not marked as sent',
      requestId: requestId,
      // without the goods the words are ours: they say what was saved and why it went no further
      errorText: alreadyHere ? l10n.purchaseOrderHereNotSent : null,
      action: () async {
        try {
          await ref.read(purchaseOrderCommandsProvider).markSent(workspaceId, order, requestId);
        } on Object catch (e, st) {
          refusal = e;
          Error.throwWithStackTrace(e, st);
        }
      },
    );
    if (!mounted) return null;
    if (refusal case final why? when !alreadyHere) AppSnack.error(context, l10n.purchaseOrderSavedNotSent(_whyNotSent(l10n, why)));
    if (sent) {
      if (alreadyHere) ref.read(orderAlreadyHereProvider.notifier).announce(order.id);
      final missed = await ref.read(agreedArticlesProvider.notifier).remember(workspaceId, order.id);
      if (mounted) tellNotRemembered(context, missed);
    } else {
      ref.invalidate(purchaseOrdersProvider(workspaceId)); // the answer may be lost and the order sent: its page shows how it stands
    }
    // the form closes its page first
    WidgetsBinding.instance.addPostFrameCallback((_) => router.go('$_ordersAddress/order/${Uri.encodeComponent(order.id)}'));
    return null;
  }
}
