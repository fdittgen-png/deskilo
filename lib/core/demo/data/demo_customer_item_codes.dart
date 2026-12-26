// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customers' codes of a business of the Demo. It answers in the server's order (our own code, a unit's code, a tag, a
// tag with our number, the customer's code) and refuses for the server's reasons.
import '../../../features/workspace/domain/workspace_permission.dart';
import 'demo_orders_domain.dart';

/// The codes a business keeps. Its orders read them for their lines, its port reads and changes them.
class DemoCustomerCodeStore {
  DemoCustomerCodeStore([Iterable<CustomerItemCode> seed = const []]) {
    for (final code in seed) {
      _codes[code.id] = code;
    }
  }

  final _codes = <String, CustomerItemCode>{};
  final _saved = <String, ({String id, int revision})>{};
  int _next = 1;

  /// Whether the business uses the function and the stock it needs.
  bool Function() on = () => true;

  /// Every code, in the order it was made.
  Iterable<CustomerItemCode> get all => _codes.values;

  /// What an order for [customerId] names on [lines], in the shape of `line_customer_code`: the preferred code of the
  /// line's unit, else the one without a unit. Null while the codes are switched off.
  Map<String, Object?>? ofLines(String customerId, List<StandaloneLine> lines) {
    if (!on()) return null;
    return {
      for (final line in lines)
        if (line.supply == 'goods' && line.lineId != null)
          line.lineId!: ?_ofLine(customerId, line),
    };
  }

  /// The preferred code of [line]; null when the customer has none for its article.
  Map<String, Object?>? _ofLine(String customerId, StandaloneLine line) {
    final fits = [
      for (final c in all)
        if (c.preferred && c.active && c.customerId == customerId && c.article.id == line.itemId &&
            c.variant?.id == line.variantId && (c.unit == null || c.unit == line.unitCode))
          c,
    ]..sort((a, b) => (a.unit == null ? 1 : 0).compareTo(b.unit == null ? 1 : 0));
    final code = fits.firstOrNull;
    return code == null ? null : {'code': code.code, 'kind': code.kind.name};
  }
}

/// A tag's code as the server keeps it: without the separators of a reader, in capitals.
String _tagText(String code) => code.replaceAll(RegExp(r'[\s:.\-]'), '').toUpperCase();

/// The customers' codes of a business of the Demo, over what its stock and its customers say.
class DemoCustomerItemCodes implements CustomerItemCodesPort {
  DemoCustomerItemCodes(
    this._store, {
    required this.held,
    required this.customerName,
    required this.article,
    required this.unitsOf,
    required this.variantsOf,
    required this.ownMeaning,
  });

  final DemoCustomerCodeStore _store;

  /// The rights of the person looking.
  final Set<WorkspacePermission> Function() held;

  /// The name of a customer; null for none of the business's.
  final String? Function(String id) customerName;

  /// An article of the business; null for none of its own.
  final CodeArticle? Function(String id) article;

  /// The package units of an article.
  final Future<Set<String>> Function(String itemId) unitsOf;

  /// The variants of an article, by id, with their names.
  final Future<Map<String, String>> Function(String itemId) variantsOf;

  /// What a code means as one of the business's own codes or tags; null when it is none.
  final Future<CodeMeaning?> Function(String code) ownMeaning;

  /// Refuses while the function is off, and to a person with none of [rights].
  void _check(Set<WorkspacePermission> rights) {
    if (!held().any(rights.contains)) throw const CustomerCodesDenied();
    if (!_store.on()) throw const CustomerCodesOff();
  }

  static const _readers = {
    WorkspacePermission.viewFinances,
    WorkspacePermission.issueInvoices,
    WorkspacePermission.manageBillingCustomers,
  };

  @override
  Future<List<CustomerItemCode>> codes(String workspaceId, {String? customerId, String? itemId}) async {
    _check(_readers);
    int byUse(CustomerItemCode c) => (c.active ? 0 : 2) + (c.preferred ? 0 : 1);
    return [
      for (final c in _store.all)
        if (c.customerId == customerId || c.article.id == itemId) c,
    ]..sort((a, b) {
      final names = a.customerName.toLowerCase().compareTo(b.customerName.toLowerCase());
      if (names != 0) return names;
      final use = byUse(a).compareTo(byUse(b));
      return use != 0 ? use : a.code.compareTo(b.code);
    });
  }

  @override
  Future<({String id, int revision})> save(
    String workspaceId,
    CustomerItemCodeDraft draft, {
    String? codeId,
    int? expectedRevision,
    required String requestId,
  }) async {
    if (!held().contains(WorkspacePermission.manageStock)) throw const CustomerCodesDenied();
    _check(_readers);
    if (_store._saved[requestId] case final done?) return done;
    final old = codeId == null ? null : _store._codes[codeId];
    if (codeId != null && old == null) throw const CustomerCodeGone();
    if (old != null && old.revision != expectedRevision) throw const CustomerCodeStale();
    final next = await _judged(draft, old);
    _store._codes[next.id] = next;
    return _store._saved[requestId] = (id: next.id, revision: next.revision);
  }

  /// The code [draft] makes of [old] (null: a new one), or the refusal the server gives, field by field in its order.
  Future<CustomerItemCode> _judged(CustomerItemCodeDraft draft, CustomerItemCode? old) async {
    final sent = draft.toJson();
    final customerId = draft.customerId ?? old?.customerId ?? '';
    final name = customerName(customerId) ?? (customerId == old?.customerId ? old?.customerName : null);
    if (name == null) throw const CustomerCodeRefused('customer_id', CustomerCodeReason.unknownReference);
    final item = article(draft.itemId ?? old?.article.id ?? '');
    if (item == null) throw const CustomerCodeRefused('item_id', CustomerCodeReason.itemForeign);
    final variantId = sent.containsKey('variant_id') ? draft.variantId : old?.variant?.id;
    final variantName = variantId == null ? null : (await variantsOf(item.id))[variantId];
    if (variantId != null && variantName == null) {
      throw const CustomerCodeRefused('variant_id', CustomerCodeReason.variantUnknown);
    }
    final unit = sent.containsKey('unit') ? draft.unit : old?.unit;
    if (unit != null && !(await unitsOf(item.id)).contains(unit)) {
      throw const CustomerCodeRefused('unit', CustomerCodeReason.unitNotOfItem);
    }
    final kind = draft.kind ?? old?.kind ?? CustomerCodeKind.barcode;
    final typed = (draft.code ?? old?.code ?? '').trim();
    final code = kind == CustomerCodeKind.rfid ? _tagText(typed) : typed;
    final shaped = kind != CustomerCodeKind.rfid || RegExp(r'^[0-9A-F]+$').hasMatch(code);
    if (code.isEmpty || code.length > customerCodeLongest || !shaped) {
      throw const CustomerCodeRefused('code', CustomerCodeReason.codeMalformed);
    }
    final next = CustomerItemCode(
      id: old?.id ?? 'demo-customer-code-new-${_store._next++}',
      customerId: customerId,
      customerName: name,
      article: item,
      variant: variantId == null ? null : (id: variantId, label: variantName ?? ''),
      unit: unit,
      code: code,
      kind: kind,
      preferred: draft.preferred ?? old?.preferred ?? false,
      active: draft.active ?? old?.active ?? true,
      revision: (old?.revision ?? 0) + 1,
    );
    _refuseTwice(next);
    return next;
  }

  /// Refuses [next] when its customer has the code already, or another preferred one for the same article.
  void _refuseTwice(CustomerItemCode next) {
    final others = [for (final c in _store.all) if (c.id != next.id && c.customerId == next.customerId) c];
    if (others.any((c) => c.kind == next.kind && c.code == next.code)) {
      throw const CustomerCodeRefused('code', CustomerCodeReason.codeDuplicate);
    }
    final same = others.any(
      (c) => c.preferred && c.active && c.article.id == next.article.id && c.variant?.id == next.variant?.id && c.unit == next.unit,
    );
    if (next.preferred && next.active && same) {
      throw const CustomerCodeRefused('preferred', CustomerCodeReason.preferredTwice);
    }
  }

  @override
  Future<CodeMeaning> resolve(String workspaceId, String customerId, String code) async {
    _check(const {WorkspacePermission.issueInvoices});
    if (customerName(customerId) == null) {
      throw const CustomerCodeRefused('customer_id', CustomerCodeReason.unknownReference);
    }
    final typed = code.trim();
    if (await ownMeaning(typed) case final own?) return own;
    // two kinds of code on one article and unit are one answer
    final found = <(String, String?, String?), CodeMeaning>{};
    for (final c in _store.all) {
      if (!c.active || c.customerId != customerId || !c.article.active) continue;
      if (c.code != (c.kind == CustomerCodeKind.rfid ? _tagText(typed) : typed)) continue;
      found[(c.article.id, c.variant?.id, c.unit)] = CodeMeaning(
        code: typed, matchedBy: CodeMatch.customerCode, article: c.article, variant: c.variant, unit: c.unit,
      );
    }
    final fits = found.values.toList()..sort((a, b) => a.article!.name.toLowerCase().compareTo(b.article!.name.toLowerCase()));
    if (fits.length > 1) {
      throw CustomerCodeAmbiguous(typed, [for (final m in fits) (article: m.article!, variant: m.variant, unit: m.unit)]);
    }
    return fits.firstOrNull ?? CodeMeaning(code: typed);
  }
}
