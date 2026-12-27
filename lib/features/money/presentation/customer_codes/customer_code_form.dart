// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of one customer's code: whose it is, the article it stands for with its variant and unit, the code and its kind,
// and whether documents name it. Every rule is the server's; what it refuses stands at the field it names.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_customer.dart';
import '../../domain/customer_item_code.dart';
import '../../domain/invoice_goods.dart';
import '../../domain/line_variant.dart';
import '../../providers/billing_customer_providers.dart' show billingCustomersProvider;
import '../../providers/customer_item_code_providers.dart';
import '../../providers/item_variants_provider.dart';
import '../../providers/line_unit_offer.dart' show refreshItemUnits, watchItemUnits;
import '../../providers/pickable_units_provider.dart' show ItemOrderUnits;
import '../../providers/standalone_invoice_providers.dart' show invoiceGoodsItemsProvider;
import '../customer_name_text.dart';
import '../was_member_text.dart';
import 'customer_code_text.dart';

/// Opens the form of [code], or of a new one of [owner]: the customer or the article the card stands on is given, the
/// other one is chosen.
Future<void> showCustomerCodeForm(BuildContext context, {required CustomerCodesKey owner, CustomerItemCode? code}) =>
    showTask<bool>(
      context,
      size: TaskSize.standard,
      builder: (_) => CustomerCodeForm(owner: owner, code: code),
    );

/// The form while it is open.
@visibleForTesting
class CustomerCodeForm extends ConsumerStatefulWidget {
  const CustomerCodeForm({super.key, required this.owner, required this.code});

  final CustomerCodesKey owner;
  final CustomerItemCode? code;

  @override
  ConsumerState<CustomerCodeForm> createState() => _CustomerCodeFormState();
}

class _CustomerCodeFormState extends ConsumerState<CustomerCodeForm> {
  late final CustomerItemCodesPort _port = ref.read(customerItemCodesPortProvider);
  late final SavedTables _saves = SavedTables(ref, const ['customer_item_codes']);
  late final TextEditingController _code = TextEditingController(text: widget.code?.code);
  late String? _customer = widget.code?.customerId ?? widget.owner.customerId;
  late String? _item = widget.code?.article.id ?? widget.owner.itemId;
  late String? _variant = widget.code?.variant?.id;
  late String? _unit = widget.code?.unit;
  late CustomerCodeKind _kind = widget.code?.kind ?? CustomerCodeKind.reference;
  late bool _preferred = widget.code?.preferred ?? false;
  late bool _perUnit = widget.code?.perUnit ?? false;
  late bool _active = widget.code?.active ?? true;

  /// One per form: a retry of the same save answers once.
  final String _requestId = newRequestId();

  /// What the server refused last, under its field.
  Map<String, String> _refused = const {};

  String get _workspace => widget.owner.workspaceId;

  /// What the form says now.
  CustomerItemCodeDraft get _draft => CustomerItemCodeDraft(
    customerId: _customer,
    itemId: _item,
    variantId: _variant,
    unit: _unit,
    code: _code.text.trim(),
    // a kind this build does not know keeps what the server has
    kind: _kind == CustomerCodeKind.unknown ? null : _kind,
    preferred: _preferred,
    perUnit: _perUnit,
    active: _active,
  );

  /// Whether only the use of the code changes: then nothing else is sent.
  bool get _onlyUse => switch (widget.code) {
    final read? =>
      _active != read.active &&
          read.sameArticleAs(_draft) &&
          read.code == _code.text.trim() &&
          read.kind == _kind &&
          read.preferred == _preferred &&
          read.perUnit == _perUnit,
    null => false,
  };

  /// What is missing or does not go together, before anything is sent.
  Map<String, String> _missing(AppLocalizations l10n) => {
    if (_customer == null) 'customer_id': l10n.customerCodeRequiredCustomer,
    if (_item == null) 'item_id': l10n.customerCodeRequiredItem,
    if (_code.text.trim().isEmpty)
      'code': l10n.customerCodeRequiredCode
    else if (_code.text.trim().length > customerCodeLongest)
      'code': customerCodeReasonText(l10n, CustomerCodeReason.codeMalformed, kind: _kind),
    if (_perUnit && !_preferred) 'per_unit': customerCodeReasonText(l10n, CustomerCodeReason.needsPreferred),
  };

  /// Saves the code; null once it is done, else why not. After a refusal the card behind the form shows what the server
  /// holds, and the refusal is told at its field.
  Future<String?> _save(AppLocalizations l10n) async {
    Object? failure;
    _refused = const {};
    final draft = _draft;
    final problem = await guardSave(
      saves: _saves,
      domain: 'money',
      message: 'a customer code was not saved',
      requestId: _requestId,
      action: () => _port.save(
        _workspace,
        _onlyUse ? CustomerItemCodeDraft.use(active: _active) : draft,
        codeId: widget.code?.id,
        expectedRevision: widget.code?.revision,
        requestId: _requestId,
      ),
      problem: (e) {
        failure = e;
        return customerCodeProblemText(l10n, e);
      },
    );
    if (problem == null) return null;
    await _saves.readAgain();
    if (failure case CustomerCodeRefused(:final field, :final reason) when _shown(draft).contains(field)) {
      final other = reason == CustomerCodeReason.preferredTwice ? await _preferredNow(draft) : null;
      _refused = {field: customerCodeReasonText(l10n, reason, kind: _kind, preferred: other)};
    }
    return problem;
  }

  /// The fields the form shows for [draft]: a refusal of another one is said above the button.
  Set<String> _shown(CustomerItemCodeDraft draft) => {
    'code',
    'preferred',
    'per_unit',
    if (widget.owner.customerId == null) 'customer_id',
    if (widget.owner.itemId == null) 'item_id',
    if (draft.variantId != null) 'variant_id',
    if (draft.unit != null) 'unit',
  };

  /// [value] where it is among [items], which may have been read anew without it; else nothing is chosen.
  static String? _among(String? value, List<(String?, String)> items) => items.any((i) => i.$1 == value) ? value : null;

  /// The code that is the preferred one for what [draft] names, from the list just read; null when it is not there.
  Future<String?> _preferredNow(CustomerItemCodeDraft draft) async {
    if (!mounted) return null;
    final codes = await guardRead<List<CustomerItemCode>>(
      domain: 'money',
      message: 'the preferred code of an article could not be read',
      read: () => ref.read(customerItemCodesProvider(widget.owner).future),
      fallback: (_) => const [], // empty-ok: the refusal is still said, only without naming the other code
    );
    return codes
        .where((c) => c.id != widget.code?.id && c.preferred && c.active && c.sameArticleAs(draft))
        .firstOrNull
        ?.code;
  }

  /// Takes a choice into the form and shows it.
  void _set(VoidCallback refresh, VoidCallback change) {
    setState(change);
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final item = _item;
    // the page the card stands on says one of the two; only the other one is chosen
    final customers = widget.owner.customerId == null ? ref.watch(billingCustomersProvider(_workspace)).settledRead : null;
    final goods = widget.owner.itemId == null ? ref.watch(invoiceGoodsItemsProvider(_workspace)) : null;
    final variants = item == null ? null : ref.watch(itemVariantsProvider((workspaceId: _workspace, itemId: item)));
    final units = item == null
        ? null
        : watchItemUnits(ref, workspaceId: _workspace, itemId: item);
    return AppFormSheet(
      title: widget.code == null ? l10n.customerCodeNew : l10n.customerCodeChange,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('customer-code-save'),
      onDispose: _code.dispose,
      validate: () => _missing(l10n),
      refusedFields: () => _refused,
      onSubmit: () => _save(l10n),
      builder: (context, refresh) => [
        if (customers != null) ..._customerField(l10n, customers, refresh),
        if (goods != null) ..._itemField(l10n, goods, refresh),
        if (variants != null) ..._variantField(l10n, variants, refresh),
        if (units != null) ..._unitField(l10n, units, refresh),
        AppDropdownField<CustomerCodeKind>(
          key: const ValueKey('customer-code-kind'),
          label: l10n.customerCodeFieldKind,
          value: _kind,
          items: [
            for (final k in {...CustomerCodeKind.offered, _kind}) (k, customerCodeKindText(l10n, k)),
          ],
          onChanged: (k) => _set(refresh, () => _kind = k ?? _kind),
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('customer-code-code'),
          controller: _code,
          fieldKey: 'code',
          label: l10n.customerCodeFieldCode,
        ),
        const FormGap(),
        AppSwitchRow(
          key: const ValueKey('customer-code-preferred'),
          title: l10n.customerCodeFieldPreferred,
          subtitle: l10n.customerCodePreferredHelp,
          value: _preferred,
          onChanged: (on) => _set(refresh, () => _preferred = on),
        ),
        const FieldProblem(fieldKey: 'preferred'),
        AppSwitchRow(
          key: const ValueKey('customer-code-per-unit'),
          title: l10n.customerCodeFieldPerUnit,
          subtitle: l10n.customerCodePerUnitHelp,
          value: _perUnit,
          // what is on can always be switched off, also after the preferred code was
          onChanged: _preferred || _perUnit ? (on) => _set(refresh, () => _perUnit = on) : null,
        ),
        const FieldProblem(fieldKey: 'per_unit'),
        // a new code is in use
        if (widget.code != null)
          AppSwitchRow(
            key: const ValueKey('customer-code-active'),
            title: l10n.customerCodeFieldInUse,
            subtitle: l10n.customerCodeInUseHelp,
            value: _active,
            onChanged: (on) => _set(refresh, () => _active = on),
          ),
      ],
    );
  }

  /// The customers a code can be of: those not archived, and the one the code has.
  List<Widget> _customerField(AppLocalizations l10n, AsyncValue<List<BillingParty>> read, VoidCallback refresh) {
    final held = widget.code;
    final offered = [
      for (final c in read.settled ?? const <BillingParty>[]) // empty-ok: a failed read is told under the field
        if (c.isCustomer && !c.archived)
          (c.subjectId, nameWithWasMember(context, customerNameText(l10n, c.displayName), c.wasMember)),
    ];
    final items = [
      if (held != null && !offered.any((c) => c.$1 == held.customerId))
        (held.customerId, customerNameText(l10n, held.customerName)),
      ...offered,
    ];
    return [
      AppDropdownField<String>(
        key: const ValueKey('customer-code-customer'),
        fieldKey: 'customer_id',
        label: l10n.invoicingColCustomer,
        value: _among(_customer, items),
        items: items,
        onChanged: (id) => _set(refresh, () => _customer = id),
      ),
      ..._unread(read, onRetry: () => ref.invalidate(billingCustomersProvider(_workspace))),
    ];
  }

  /// The articles a code can stand for: what the business keeps in stock and sells, and the one the code has.
  List<Widget> _itemField(AppLocalizations l10n, AsyncValue<List<InvoiceGoodsItem>> read, VoidCallback refresh) {
    final held = widget.code?.article;
    final offered = read.settled ?? const <InvoiceGoodsItem>[]; // empty-ok: a failed read is told under the field
    final items = [
      if (held != null && !offered.any((g) => g.id == held.id)) (held.id, held.name),
      for (final g in offered) (g.id, g.name),
    ];
    return [
      AppDropdownField<String>(
        key: const ValueKey('customer-code-item'),
        fieldKey: 'item_id',
        label: l10n.customerCodeFieldItem,
        value: _among(_item, items),
        items: items,
        // another article has other variants and units
        onChanged: (id) => _set(refresh, () {
          if (id != _item) _variant = _unit = null;
          _item = id;
        }),
      ),
      ..._unread(read, onRetry: () => ref.invalidate(invoiceGoodsItemsProvider(_workspace))),
    ];
  }

  /// The variants of the chosen article; no field where it has none.
  List<Widget> _variantField(AppLocalizations l10n, AsyncValue<List<LineVariant>> read, VoidCallback refresh) {
    final offered = read.settled ?? const <LineVariant>[]; // empty-ok: a failed read is told under the field
    final kept = switch (widget.code?.variant) {
      final v? when v.id == _variant && !offered.any((o) => o.id == v.id) => v,
      _ => null,
    };
    final items = [
      (null, l10n.stockMappingNoVariant),
      if (kept != null) (kept.id, kept.label),
      for (final v in offered) (v.id, v.label),
    ];
    return [
      if (offered.isNotEmpty || kept != null)
        AppDropdownField<String?>(
          key: const ValueKey('customer-code-variant'),
          fieldKey: 'variant_id',
          label: l10n.standaloneFieldVariant,
          value: _among(_variant, items),
          items: items,
          onChanged: (id) => _set(refresh, () => _variant = id),
        ),
      ..._unread(read, onRetry: () => ref.invalidate(itemVariantsProvider), under: offered.isNotEmpty || kept != null),
    ];
  }

  /// The unit the article is counted in and those it is packed in; no field where it has no other unit.
  List<Widget> _unitField(AppLocalizations l10n, AsyncValue<ItemOrderUnits?> read, VoidCallback refresh) {
    final known = read.settled;
    final packs = {...?known?.packageUnits, ?_unit};
    final counted = known?.inventoryUnit ?? widget.code?.article.unit;
    String named(String code) => customerCodeUnitText(l10n, known?.units ?? const [], code); // empty-ok: a unit without a label is named by its code
    return [
      if (packs.isNotEmpty)
        AppDropdownField<String?>(
          key: const ValueKey('customer-code-unit'),
          fieldKey: 'unit',
          label: l10n.customerCodeFieldUnit,
          value: _unit,
          items: [
            (null, counted == null || counted.isEmpty ? l10n.customerCodeFieldItem : named(counted)),
            for (final u in packs) (u, named(u)),
          ],
          onChanged: (u) => _set(refresh, () => _unit = u),
        ),
      ..._unread(
        read,
        onRetry: () => refreshItemUnits(ref, workspaceId: _workspace, itemId: _item!),
        under: packs.isNotEmpty,
      ),
    ];
  }

  /// The gap under a field, after a word about its choices where they could not be read; without a field ([under] is
  /// false) only that word.
  List<Widget> _unread(AsyncValue<Object?> read, {required VoidCallback onRetry, bool under = true}) {
    final error = read.isLoading ? null : read.error;
    return [
      if (error != null) ReadFailureBanner(error: error, onRetry: onRetry),
      if (under || error != null) const FormGap(),
    ];
  }
}
