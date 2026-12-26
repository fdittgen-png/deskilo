// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a customer calls the business's articles: codes that find an item on a quote or an order for that customer and
// stand on what the customer receives. They never become codes or tags of the business. The rules are the server's; this
// file holds what it answers and why it refuses.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import '../../../core/failure/app_failure.dart' show TypedRefusal;

/// What a customer's code is read from.
enum CustomerCodeKind {
  /// Printed on goods and scanned, compared exactly.
  barcode,

  /// On a radio tag; kept without separators and in capitals, as the business's own tags are.
  rfid,

  /// An article number that is typed or read out.
  reference,

  /// A kind a newer server knows and this build does not: it is shown and never offered.
  unknown;

  /// The kinds a form offers.
  static const offered = [barcode, rfid, reference];

  /// The kind the server calls [wire].
  static CustomerCodeKind fromWire(String? wire) => values.firstWhere((k) => k.name == wire, orElse: () => unknown);
}

/// The most characters a customer's code has.
const customerCodeLongest = 96;

/// The article a code stands for: its id, its name and the unit it is counted in.
@immutable
class CodeArticle {
  const CodeArticle({required this.id, required this.name, this.unit, this.active = true});

  /// Reads the `item` of an answer.
  factory CodeArticle.fromJson(JsonReader r) => CodeArticle(
    id: r.string('id'),
    name: r.stringOr('name'),
    unit: r.stringOrNull('unit'),
    active: r.boolOr('active', fallback: true),
  );

  final String id;
  final String name;
  final String? unit;
  final bool active;
}

/// A variant of an article, as a code names it.
typedef CodeVariant = ({String id, String label});

/// The variant under the key `variant` of [r]; null when the code is of the article itself.
CodeVariant? _variantOf(JsonReader r) => switch (r.objectOrNull('variant')) {
  final v? => (id: v.string('id'), label: v.stringOr('label')),
  null => null,
};

/// One code of one customer, as the cards on the item and on the customer show it.
@immutable
class CustomerItemCode {
  const CustomerItemCode({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.article,
    required this.code,
    required this.kind,
    required this.revision,
    this.variant,
    this.unit,
    this.preferred = false,
    this.perUnit = false,
    this.active = true,
  });

  /// Reads one row of `customer_item_codes_v1`.
  factory CustomerItemCode.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'customer_item_codes_v1');
    final customer = JsonReader.of(r.raw('customer'), context: 'customer_item_codes_v1.customer');
    return CustomerItemCode(
      id: r.string('id'),
      customerId: customer.string('id'),
      customerName: customer.stringOr('name'),
      article: CodeArticle.fromJson(JsonReader.of(r.raw('item'), context: 'customer_item_codes_v1.item')),
      variant: _variantOf(r),
      unit: r.stringOrNull('unit'),
      code: r.string('code'),
      kind: CustomerCodeKind.fromWire(r.stringOrNull('kind')),
      preferred: r.isTrue('preferred'),
      perUnit: r.isTrue('per_unit'),
      active: r.isTrue('active'),
      revision: r.integer('revision'),
    );
  }

  final String id;
  final String customerId;
  final String customerName;
  final CodeArticle article;
  final CodeVariant? variant;

  /// The package unit the code is on; null: the unit the article is counted in.
  final String? unit;
  final String code;
  final CustomerCodeKind kind;

  /// Whether documents name this code for its article, variant and unit.
  final bool preferred;

  /// Whether a delivery asks for a code of the customer on each unit; only a preferred code does.
  final bool perUnit;

  /// False for a code no longer used; it stays readable.
  final bool active;

  /// What a change names, so that it is refused after somebody else's.
  final int revision;

  /// Whether it names the same article, variant and unit of the same customer as [draft].
  bool sameArticleAs(CustomerItemCodeDraft draft) =>
      customerId == draft.customerId && article.id == draft.itemId && variant?.id == draft.variantId && unit == draft.unit;
}

/// What a save sends: a whole code, or with [CustomerItemCodeDraft.use] only whether it is used.
@immutable
class CustomerItemCodeDraft {
  const CustomerItemCodeDraft({
    this.customerId,
    this.itemId,
    this.variantId,
    this.unit,
    this.code,
    this.kind,
    this.preferred,
    this.perUnit,
    this.active,
  }) : _whole = customerId != null;

  /// Stops using a code, or uses it again; nothing else of it is sent, so nobody's change in between is overwritten.
  const CustomerItemCodeDraft.use({required bool this.active})
    : customerId = null, itemId = null, variantId = null, unit = null, code = null, kind = null, preferred = null, perUnit = null, _whole = false;

  final String? customerId;
  final String? itemId;
  final String? variantId;
  final String? unit;
  final String? code;
  final CustomerCodeKind? kind;
  final bool? preferred;
  final bool? perUnit;
  final bool? active;

  /// A whole code says "no variant" and "no unit" too; a part of one leaves out what it does not change.
  final bool _whole;

  /// The keys of the server's command; one left out keeps its value there.
  Map<String, Object?> toJson() => {
    'customer_id': ?customerId,
    'item_id': ?itemId,
    if (_whole || variantId != null) 'variant_id': variantId,
    if (_whole || unit != null) 'unit': unit,
    'code': ?code,
    'kind': ?kind?.name,
    'preferred': ?preferred,
    'per_unit': ?perUnit,
    'active': ?active,
  };
}

/// What made a scanned or typed code mean an article, in the order the server asks.
enum CodeMatch {
  ownCode('own_code'),
  gtin('gtin'),
  unitCode('unit_code'),
  tag('tag'),

  /// A tag that carries the number of our barcode.
  sgtin('sgtin'),
  customerCode('customer_code');

  const CodeMatch(this.wire);

  final String wire;

  /// The match the server calls [wire]; null when the code means nothing, or something this build does not know.
  static CodeMatch? fromWire(String? wire) => values.where((m) => m.wire == wire).firstOrNull;

  /// Whether a tag was read, ours or one that carries our number.
  bool get isTag => this == tag || this == sgtin;
}

/// What a code means on a document for a customer. Without an [article] it means nothing.
@immutable
class CodeMeaning {
  const CodeMeaning({required this.code, this.matchedBy, this.article, this.variant, this.unit});

  /// Reads the answer of `customer_item_code_resolve_v1`.
  factory CodeMeaning.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'customer_item_code_resolve_v1');
    final item = r.objectOrNull('item');
    return CodeMeaning(
      code: r.stringOr('code'),
      matchedBy: CodeMatch.fromWire(r.stringOrNull('matched_by')),
      article: item == null ? null : CodeArticle.fromJson(item),
      variant: _variantOf(r),
      unit: r.objectOrNull('unit')?.stringOrNull('unit'),
    );
  }

  final String code;
  final CodeMatch? matchedBy;
  final CodeArticle? article;
  final CodeVariant? variant;

  /// The package unit the code is on; null: the unit the article is counted in.
  final String? unit;
}

/// The customer's code of one line of an order.
typedef LineCustomerCode = ({String code, CustomerCodeKind kind});

/// The codes of an order revision's lines by line id (`line_customer_code`); empty when the business does not use them.
Map<String, LineCustomerCode> lineCustomerCodesOf(JsonReader r) => switch (r.objectOrNull('line_customer_code')) {
  final codes? => {
    for (final id in codes.json.keys)
      if (codes.objectOrNull(id) case final c?) id: (code: c.string('code'), kind: CustomerCodeKind.fromWire(c.stringOrNull('kind'))),
  },
  null => const {},
};

/// Why a field of a customer's code was refused.
enum CustomerCodeReason {
  /// The customer has the same code already, perhaps one no longer used.
  codeDuplicate('code_duplicate'),

  /// Another code is the preferred one for the same article, variant and unit.
  preferredTwice('preferred_twice'),

  /// A code on each unit is asked for by a code that is not the preferred one.
  needsPreferred('needs_preferred'),

  /// The customer is none of this business, or one put away.
  unknownReference('unknown_reference'),
  itemForeign('item_foreign'),
  variantUnknown('variant_unknown'),
  unitNotOfItem('unit_not_of_item'),

  /// Empty, too long, or no RFID code.
  codeMalformed('code_malformed'),

  /// A reason this build does not know.
  unknown('');

  const CustomerCodeReason(this.wire);

  final String wire;

  /// The reason the server calls [wire]; [unknown] for one this build does not know.
  static CustomerCodeReason fromWire(String? wire) => values.firstWhere((r) => r.wire == wire, orElse: () => unknown);
}

/// Why a customer's codes could not be read, saved or asked.
sealed class CustomerCodeFailure implements TypedRefusal {
  const CustomerCodeFailure();
}

/// One field was refused.
final class CustomerCodeRefused extends CustomerCodeFailure {
  const CustomerCodeRefused(this.field, this.reason);

  /// The server's key of the field (`code`, `preferred`, `customer_id`...).
  final String field;
  final CustomerCodeReason reason;

  @override
  String toString() => 'CustomerCodeRefused($field: ${reason.wire})';
}

/// The code stands for several articles, or several units of one: the person says which.
final class CustomerCodeAmbiguous extends CustomerCodeFailure {
  const CustomerCodeAmbiguous(this.code, this.articles);

  final String code;
  final List<({CodeArticle article, CodeVariant? variant, String? unit})> articles;
}

/// Somebody changed the code since it was read.
final class CustomerCodeStale extends CustomerCodeFailure {
  const CustomerCodeStale();
}

/// There is no such code in this business any more.
final class CustomerCodeGone extends CustomerCodeFailure {
  const CustomerCodeGone();
}

/// The function, or the stock it needs, is switched off.
final class CustomerCodesOff extends CustomerCodeFailure {
  const CustomerCodesOff();
}

/// The person lacks the right.
final class CustomerCodesDenied extends CustomerCodeFailure {
  const CustomerCodesDenied();
}

/// The customers' codes on the server or in the Demo. Every refusal is a [CustomerCodeFailure].
abstract interface class CustomerItemCodesPort {
  /// The codes of one customer or of one item, those no longer used too; exactly one of the two is named.
  Future<List<CustomerItemCode>> codes(String workspaceId, {String? customerId, String? itemId});

  /// Makes a code, or changes [codeId] as it was read at [expectedRevision].
  Future<({String id, int revision})> save(
    String workspaceId,
    CustomerItemCodeDraft draft, {
    String? codeId,
    int? expectedRevision,
    required String requestId,
  });

  /// What [code] means on a quote or an order for [customerId].
  Future<CodeMeaning> resolve(String workspaceId, String customerId, String code);
}
