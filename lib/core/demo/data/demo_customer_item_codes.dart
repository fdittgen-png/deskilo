// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customers' codes of a business of the Demo. It answers in the server's order (our own code, a unit's code, a tag,
// a tag with our number, the customer's code) and refuses for the server's reasons.
import '../../text/collation.dart' show compareNames;
import 'demo_orders_domain.dart';
import 'demo_preferred_on_move.dart';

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

  final _preferred = DemoPreferredOnMove();

  /// The codes [customerId] orders by, by id: what goes with them when two records are joined.
  List<String> usedBy(String customerId) => [for (final c in all) if (c.active && c.customerId == customerId) c.id];

  /// Whether [customerId] has the code [id] too.
  bool hasTwin(String id, String customerId) {
    final c = _codes[id];
    return all.any((o) => o.customerId == customerId && o.kind == c?.kind && o.code == c?.code);
  }

  /// Gives the code [id] to [customerId], named [name]; whoever has a preferred code for that article keeps theirs.
  void move(String id, String customerId, String name) {
    final c = _codes[id];
    if (c == null) return;
    final taken = all.any((o) =>
        o.id != id && o.customerId == customerId && o.preferred && o.active && o.article.id == c.article.id &&
        o.variant?.id == c.variant?.id && o.unit == c.unit);
    _codes[id] = CustomerItemCode(
      id: id, customerId: customerId, customerName: name, article: c.article, variant: c.variant, unit: c.unit,
      code: c.code, kind: c.kind, perUnit: c.perUnit, active: c.active, revision: c.revision,
      preferred: _preferred.after(id, c.revision, preferred: c.preferred, taken: taken),
    );
  }

  /// How the code [id] stands: how often it was saved, and whether it is the preferred one.
  String stands(String id) => switch (_codes[id]) {
    final c? => '${c.revision} ${c.preferred}',
    null => '',
  };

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
    final code = forLine(customerId, itemId: line.itemId, variantId: line.variantId, unit: line.unitCode);
    return code == null ? null : {'code': code.code, 'kind': code.kind.name};
  }

  /// The code a document names for [customerId] on a line of [itemId] in [unit], and the one its delivery asks: the
  /// preferred code of that unit, else the one without a unit. Null when there is none or the codes are switched off.
  CustomerItemCode? forLine(
    String customerId, {
    required String? itemId,
    required String? variantId,
    required String? unit,
  }) {
    if (!on()) return null;
    final fits = [
      for (final c in all)
        if (c.preferred && c.active && c.customerId == customerId && c.article.id == itemId &&
            c.variant?.id == variantId && (c.unit == null || c.unit == unit))
          c,
    ]..sort((a, b) => (a.unit == null ? 1 : 0).compareTo(b.unit == null ? 1 : 0));
    return fits.firstOrNull;
  }
}

/// A tag's code as the server keeps it: without the separators of a reader, in capitals.
String _tagText(String code) => code.replaceAll(RegExp(r'[\s:.\-]'), '').toUpperCase();

/// The customers' codes of a business of the Demo, over what its stock and its customers say.
class DemoCustomerItemCodes implements CustomerItemCodesPort {
  DemoCustomerItemCodes(
    this._store, {
    required this.mayRead,
    required this.mayConfigure,
    required this.mayWriteOrders,
    required this.customerName,
    required this.article,
    required this.unitsOf,
    required this.variantsOf,
    required this.ownMeaning,
  });

  final DemoCustomerCodeStore _store;

  /// Whether the person looking may read the customers.
  final bool Function() mayRead;

  /// Whether they configure the stock.
  final bool Function() mayConfigure;

  /// Whether they write quotes and orders.
  final bool Function() mayWriteOrders;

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

  /// Refuses a person who is not [allowed], and everybody while the function is off.
  void _check({required bool allowed}) {
    if (!allowed) throw const CustomerCodesDenied();
    if (!_store.on()) throw const CustomerCodesOff();
  }

  @override
  Future<List<CustomerItemCode>> codes(String workspaceId, {String? customerId, String? itemId}) async {
    _check(allowed: mayRead());
    int byUse(CustomerItemCode c) => (c.active ? 0 : 2) + (c.preferred ? 0 : 1);
    return [
      for (final c in _store.all)
        if (c.customerId == customerId || c.article.id == itemId) c,
    ]..sort((a, b) {
      final names = compareNames(a.customerName, b.customerName);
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
    _check(allowed: mayConfigure() && mayRead());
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
    final customerId = draft.customerId ?? old?.customerId ?? '';
    final name = customerName(customerId) ?? (customerId == old?.customerId ? old?.customerName : null);
    if (name == null) throw const CustomerCodeRefused('customer_id', CustomerCodeReason.unknownReference);
    final on = await _articleOf(draft, old);
    final kind = draft.kind ?? old?.kind ?? CustomerCodeKind.barcode;
    final next = CustomerItemCode(
      id: old?.id ?? 'demo-customer-code-new-${_store._next++}',
      customerId: customerId,
      customerName: name,
      article: on.article,
      variant: on.variant,
      unit: on.unit,
      code: _shaped(draft.code ?? old?.code ?? '', kind),
      kind: kind,
      preferred: draft.preferred ?? old?.preferred ?? false,
      perUnit: draft.perUnit ?? old?.perUnit ?? false,
      active: draft.active ?? old?.active ?? true,
      revision: (old?.revision ?? 0) + 1,
    );
    _refuseTwice(next);
    return next;
  }

  /// The article, variant and unit [draft] names, or keeps from [old]; refused when they do not belong together.
  Future<({CodeArticle article, CodeVariant? variant, String? unit})> _articleOf(
    CustomerItemCodeDraft draft,
    CustomerItemCode? old,
  ) async {
    final sent = draft.toJson();
    final item = article(draft.itemId ?? old?.article.id ?? '');
    if (item == null) throw const CustomerCodeRefused('item_id', CustomerCodeReason.itemForeign);
    final variantId = sent.containsKey('variant_id') ? draft.variantId : old?.variant?.id;
    final label = variantId == null ? null : (await variantsOf(item.id))[variantId];
    if (variantId != null && label == null) {
      throw const CustomerCodeRefused('variant_id', CustomerCodeReason.variantUnknown);
    }
    final unit = sent.containsKey('unit') ? draft.unit : old?.unit;
    if (unit != null && !(await unitsOf(item.id)).contains(unit)) {
      throw const CustomerCodeRefused('unit', CustomerCodeReason.unitNotOfItem);
    }
    return (article: item, variant: variantId == null ? null : (id: variantId, label: label ?? ''), unit: unit);
  }

  /// [typed] as a code of [kind] is kept; refused when it cannot be one.
  static String _shaped(String typed, CustomerCodeKind kind) {
    final tag = kind == CustomerCodeKind.rfid;
    final code = tag ? _tagText(typed.trim()) : typed.trim();
    if (code.isEmpty || code.length > customerCodeLongest || (tag && !RegExp(r'^[0-9A-F]+$').hasMatch(code))) {
      throw const CustomerCodeRefused('code', CustomerCodeReason.codeMalformed);
    }
    return code;
  }

  /// Refuses [next] when its customer has the code already, when it asks for a code on each unit without being the
  /// preferred one, or when there is another preferred one for the same article.
  void _refuseTwice(CustomerItemCode next) {
    final others = [for (final c in _store.all) if (c.id != next.id && c.customerId == next.customerId) c];
    if (others.any((c) => c.kind == next.kind && c.code == next.code)) {
      throw const CustomerCodeRefused('code', CustomerCodeReason.codeDuplicate);
    }
    if (next.perUnit && !next.preferred) {
      throw const CustomerCodeRefused('per_unit', CustomerCodeReason.needsPreferred);
    }
    final same = others.any(
      (c) =>
          c.preferred &&
          c.active &&
          c.article.id == next.article.id &&
          c.variant?.id == next.variant?.id &&
          c.unit == next.unit,
    );
    if (next.preferred && next.active && same) {
      throw const CustomerCodeRefused('preferred', CustomerCodeReason.preferredTwice);
    }
  }

  @override
  Future<CodeMeaning> resolve(String workspaceId, String customerId, String code) async {
    _check(allowed: mayWriteOrders());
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
    final fits = found.values.toList()
      ..sort((a, b) => compareNames(a.article!.name, b.article!.name));
    if (fits.length > 1) {
      throw CustomerCodeAmbiguous(typed, [
        for (final m in fits) (article: m.article!, variant: m.variant, unit: m.unit),
      ]);
    }
    return fits.firstOrNull ?? CodeMeaning(code: typed);
  }
}
