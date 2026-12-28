// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo says of goods that cross a border, as the server's document_goods_abroad and the functions around it: the
// answer of a quote, an order and an invoice, what it stops, and what a person supplies. The rule itself is the app's twin,
// goodsAbroadAnswer; this unit reads its facts and keeps who said that the home VAT is right.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatTreatment, euCountryCode, uncl5305UnionGoods;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show IssuingGateValue, TaxDomain, TaxReferenceQueries;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../../../features/money/domain/customer_vat_number.dart' show vatIdSoldWith;
import '../../../../codes/dk_code.dart';
import '../../../../country/postal_geography.dart';
import '../../../../settings/setting_defaults.g.dart' show SettingDefaults;
import '../../../demo_workspace_context.dart' show demoTaxReference;
import '../../demo_feature_gate.dart' show demoFeatureRefusal;
import '../../demo_orders_domain.dart';
import '../../demo_workspace_domain.dart' show WorkspaceFeature, WorkspacePermission, effectivePermissions;
import '../../fake_billing_customers.dart';
import '../../profile_repository.dart';
import '../../workspace_repository.dart';
import '../demo_vies_repository.dart' show DemoViesChecks;
import 'demo_charge_facts.dart' show demoChargeFact;
import 'demo_standalone_domain.dart' show ChargeGoesWith;

/// A revision of a quote or an order as the answer reads it; [quoteId] of an order is the quote it was made from.
typedef DemoGoodsRevision = ({
  String subjectId,
  Map<String, Object?> header,
  List<StandaloneLine> lines,
  String? quoteId,
  String? orderId,
});

/// One record of who said that the home VAT is right for a way.
typedef DemoHomeVatRecord = ({
  String id,
  String? quoteId,
  String? orderId,
  String from,
  String to,
  GoodsSender sender,
  String reason,
  DateTime on,
  String by,
});

/// Where a customer's country is kept: the business's billing record, the managed identity, or the person's own profile.
enum _Owner { billing, identity, person }

/// Goods that cross a border, for the documents of one Demo space.
class DemoGoodsAbroad implements GoodsAbroadRepository {
  DemoGoodsAbroad(this._business, this._clock);

  final FakeWorkspaceRepository? Function() _business;
  final DateTime Function() _clock;

  /// The billing customers and the profiles of the space; unset (the widget tests), no document is asked about.
  FakeBillingCustomerRepository Function()? customers;
  FakeProfileRepository Function()? profiles;

  /// The latest revision of an order and of a quote, or the one an invoice is made from ([inForce]).
  DemoGoodsRevision? Function(String id, {required bool inForce}) orderOf = _none, quoteOf = _none;
  static DemoGoodsRevision? _none(String _, {required bool inForce}) => null;

  /// What was said, the oldest first; it is only added to.
  final List<DemoHomeVatRecord> records = [];

  /// The quote or the order an invoice draft is made from, also of a deposit's.
  final Map<String, ({String? quoteId, String? orderId})> origins = {};

  /// The records an issued invoice rests on.
  final Map<String, List<DemoHomeVatRecord>> ofInvoice = {};

  /// The last checks of the customers' VAT numbers; unset (the widget tests), none was made.
  DemoViesChecks checks = DemoViesChecks();

  /// The invoice drafts that ask for a deposit.
  final Set<String> deposits = {};

  static String _code(String code) => euCountryCode(code.trim().toUpperCase(), reference: demoTaxReference());

  /// Where the country of [subjectId] stands and which one it is, '' for none: the order of the server's sources.
  ({_Owner owner, String country, String treatment}) _customer(String workspaceId, String subjectId) {
    final party = customers?.call().of(workspaceId).where((p) => p.subjectId == subjectId).firstOrNull;
    final business = _business();
    final member = business == null
        ? null
        : [business.myMember, ...business.otherMembers]
              .where((m) => m.id == subjectId && m.workspaceId == workspaceId)
              .firstOrNull;
    final treatment = VatTreatment.fromWire(member?.vatTreatment).wire;
    if (party != null) {
      return (owner: _Owner.billing, country: _code(party.draft.countryCode), treatment: treatment);
    }
    if (member != null && member.isManaged) {
      final kept = business?.managedIdentities[subjectId] ?? member.managedIdentity;
      return (owner: _Owner.identity, country: _code(kept.countryCode), treatment: treatment);
    }
    final profile = profiles?.call().profiles.where((p) => p.id == member?.userId).firstOrNull;
    return (owner: _Owner.person, country: _code(profile?.countryCode ?? ''), treatment: treatment);
  }

  /// Who sells and who buys as goods_sale_facts reads them, without the postal code the goods go to: that is the line's.
  /// [to] says where the goods go, which decides the number where none was chosen.
  GoodsSaleFacts _sale(
    String workspaceId,
    DemoGoodsRevision document,
    Iterable<String> to, {
    required bool onDay,
    required bool deposit,
  }) {
    final business = _business()!;
    final seller = business.workspaces.firstWhere((w) => w.id == workspaceId);
    final subject = document.subjectId;
    final party = customers!().of(workspaceId).where((p) => p.subjectId == subject).firstOrNull;
    final member = [business.myMember, ...business.otherMembers].where((m) => m.id == subject).firstOrNull;
    final handover = DocumentHandover.of(document.header);
    final number = vatIdSoldWith(
      customers!().vatNumbers.all(workspaceId, subject),
      chosen: handover.chosenVatId, seller: _code(seller.countryCode), to: to, //
    );
    final now = _clock();
    return GoodsSaleFacts(
      regime: seller.vatRegime,
      capacity: party?.capacity ?? member?.customerCapacity ?? 'unknown',
      vatId: number,
      check: checks.stateOf(subject, number, now, days: onDay ? 0 : _checkDays),
      sender: handover.sender,
      fromPostal: seller.postalCode,
      toPostal: '',
      deposit: deposit,
      on: isoDay(now),
    );
  }

  /// The postal code of the place in [to] goods go to: that of the copied [address], or where that one says nothing usable the
  /// one its record says today while it names the same town; without an address the customer's own, where the customer is in
  /// that country.
  String _postalOf(String workspaceId, String subjectId, HandoverAddress? address, String to, String customer) {
    final copied = address?.draft.postalCode ?? '', town = address?.draft.city ?? '';
    if (address != null && !postalCodeAsked(demoTaxReference(), to, copied)) return copied;
    if (address?.addressId case final id?) {
      final record = customers!().addresses.placeOf(workspaceId, id);
      return postalCodeForCopy(copied: town, town: record.town, postal: record.postal) ?? copied;
    }
    if (to != customer) return copied;
    final own = customers!().of(workspaceId).where((p) => p.subjectId == subjectId).firstOrNull?.draft;
    return own == null ? copied : postalCodeForCopy(copied: town, town: own.city, postal: own.postalCode) ?? copied;
  }

  /// The [frozen] invoice line made from [line], one of the typed [all], with why its goods have no VAT by the [answer]: the twin
  /// of goods_free_mark. A sale inside the Union counts on the day of its invoice, at the latest on the last day the goods
  /// delivered on [delivered] leave for it.
  Map<String, Object?> marked(
    Map<String, Object?> frozen,
    StandaloneLine line,
    List<StandaloneLine> all,
    Map<String, Object?>? answer,
    DateTime delivered,
  ) {
    final kind = switch (categoryOf(answer, line, all, '')) {
      uncl5305UnionGoods => 'union',
      'G' => 'export',
      _ => null,
    };
    if (answer == null || kind == null) return frozen;
    final ways = (answer['lines']! as List<Object?>).cast<Map<String, Object?>>();
    final way = ways.where((l) => l['line_id'] == line.lineId).firstOrNull ?? ways.first;
    final taxes = demoTaxReference();
    final nextMonth = taxes
        .ownRows(TaxDomain.issuingGate, '${answer['seller_country']}', asOf: isoDay(delivered))
        .any((r) => r.key == 'goods_union_next_month' && switch (r.value) {
          final IssuingGateValue gate => gate.supported,
          _ => false,
        });
    // day 0 of a month is the last one of the month before
    final last = nextMonth
        ? DateTime.utc(delivered.year, delivered.month + 2, 0)
        : DateTime.utc(delivered.year, delivered.month + 1, 15);
    final now = _clock(), today = DateTime.utc(now.year, now.month, now.day);
    final commercial = (frozen['commercial']! as Map).cast<String, Object?>();
    return {
      ...frozen,
      'commercial': {
        ...commercial,
        'tax_facts': {
          ...(commercial['tax_facts']! as Map).cast<String, Object?>(),
          'free_of_vat': {
            'kind': kind,
            'from': answer['from_country'],
            'to': way['to'],
            'sender': (answer['sale'] as Map?)?['sender'],
            'delivered_on': isoDay(delivered),
            if (kind == 'union') 'day': isoDay(today.isBefore(last) ? today : last),
          },
        },
      },
    };
  }

  /// How many days a check of a number counts for a quote or an order: the server's setting as every business starts with it.
  static const _checkDays = SettingDefaults.vatViesEvidenceDays;

  /// The VAT category the [line], one of [all], takes by the [answer] for the goods: K and G without VAT, '' with the home VAT;
  /// [before] for a line the answer says nothing about. A delivery charge follows the goods beside it, and is null where these
  /// differ.
  static String? categoryOf(
    Map<String, Object?>? answer,
    StandaloneLine line,
    List<StandaloneLine> all,
    String before,
  ) {
    if (answer == null || answer['customer_country'] == answer['seller_country']) return before;
    final charge = demoChargeFact(line, all)?['with'] == ChargeGoesWith.goods.wire;
    if (!line.suppliesGoods && !charge) return before;
    final said = {
      for (final l in (answer['lines']! as List<Object?>).cast<Map<String, Object?>>())
        if (charge || l['line_id'] == line.lineId) GoodsAbroadAnswer.of(l['answer']! as String),
    };
    if (said.length > 1) return null;
    return switch (said.firstOrNull) {
      GoodsAbroadAnswer.freeUnion => uncl5305UnionGoods,
      GoodsAbroadAnswer.freeExport => 'G',
      null || GoodsAbroadAnswer.customerAbroad => before,
      _ => '',
    };
  }

  /// Whether who acts may change the record of the kind [owner].
  bool _may(String workspaceId, _Owner owner) => switch (owner) {
    _Owner.billing => customers?.call().mayManage() ?? false,
    _Owner.identity => switch (_business()) {
      final b? =>
        demoFeatureRefusal(b, WorkspaceFeature.managedProfiles, workspaceId: workspaceId) == null &&
            _holds(b, workspaceId, const [WorkspacePermission.manageMembers]),
      null => false,
    },
    _Owner.person => false,
  };

  /// The facts goods_abroad_facts answers for the customer [subjectId]; null where the space knows no customers.
  Map<String, Object?>? _facts(String workspaceId, String subjectId) {
    final seller = _business()?.workspaces.where((w) => w.id == workspaceId).firstOrNull;
    if (customers == null || seller == null) return null;
    final customer = _customer(workspaceId, subjectId);
    final home = _code(seller.countryCode);
    return {
      'customer_country': customer.country,
      'country_by': customer.owner == _Owner.person ? 'person' : 'business',
      'country_may': _may(workspaceId, customer.owner),
      'address_may': _may(workspaceId, _Owner.billing),
      'treatment': customer.treatment,
      'vat_ids': [
        for (final n in customers!().vatNumbers.all(workspaceId, subjectId)) {'vat_id': n.vatId, 'country': n.country},
      ],
      'seller_country': home,
      'from_country': home,
    };
  }

  /// The records in force on a document: the latest of each way; an order counts what was said on its quote.
  List<DemoHomeVatRecord> _said(String? quoteId, String? orderId) => {
    for (final r in records)
      if ((quoteId != null && r.quoteId == quoteId) || (orderId != null && r.orderId == orderId)) (r.from, r.to): r,
  }.values.toList();

  /// Where the goods of a line go that is delivered to [address]: a country that was missing is read again.
  String _goes(String workspaceId, String subjectId, HandoverAddress address, String customerCountry) {
    if (address.draft.countryCode.isNotEmpty) return _code(address.draft.countryCode);
    return switch (address.addressId) {
      final id? => _code(customers!().addresses.countryOf(workspaceId, id)),
      null => customerCountry,
    };
  }

  /// The answer for the goods of [document], in the server's shape; null without goods. Without a [DemoGoodsRevision.header]
  /// entry of a delivery the goods change hands where they are, unless it says where the customer takes them. An invoice asks for
  /// a check of the number [onDay] and may ask a [deposit]; one written [free] knows no way, so only its customer is asked about.
  Map<String, Object?>? answer(
    String workspaceId,
    DemoGoodsRevision document, {
    bool onDay = false,
    bool deposit = false,
    bool free = false,
  }) {
    if (!document.lines.any((l) => l.suppliesGoods)) return null;
    final facts = _facts(workspaceId, document.subjectId);
    if (facts == null) return null;
    final from = facts['from_country']! as String, customer = facts['customer_country']! as String;
    final said = _said(document.quoteId, document.orderId);
    final handover = DocumentHandover.of(document.header);
    final destinations = lineDestinations(handover, document.lines);
    String goes(StandaloneLine l) => switch ((destinations[l.lineId], handover.collectedTo)) {
      (final address?, _) => _goes(workspaceId, document.subjectId, address, customer),
      (_, '') => from,
      (_, final to) => _code(to),
    };
    final sale = free || customer == facts['seller_country']
        ? null
        : _sale(
            workspaceId, document, [for (final l in document.lines) if (l.suppliesGoods) goes(l)],
            onDay: onDay, deposit: deposit, //
          );
    final lines = [
      for (final (i, l) in document.lines.indexed)
        if (l.suppliesGoods)
          if ((destinations[l.lineId], goes(l)) case (final address, final to))
              _line(i + 1, l, address, (from: from, to: to), (
                facts: facts,
                sale: sale?.goingTo(_postalOf(workspaceId, document.subjectId, address, to, customer)),
              ), said),
    ];
    final answers = {for (final l in lines) GoodsAbroadAnswer.of(l['answer']! as String)};
    final needs = {
      for (final l in lines) ...(l['missing'] as List<Object?>? ?? [l['answer']]).cast<String>(),
    }..removeWhere((w) => GoodsAbroadAnswer.of(w).invoiced || w == GoodsAbroadAnswer.customerAbroad.word);
    return {
      ...facts,
      'lines': lines,
      'said': [for (final r in said) _json(r)],
      'needs': needs.toList()..sort(),
      'state': answers.any((a) => a.refused)
          ? 'refused'
          : answers.every((a) => a.invoiced)
          ? 'ok'
          : 'open',
      'term': ?_term(workspaceId, document.header),
      if (sale != null)
        'sale': {'vat_id': sale.vatId, 'capacity': sale.capacity, 'check': sale.check, 'sender': sale.sender?.wire},
    };
  }

  /// The delivery term [header] names, while the business [workspaceId] delivers goods: as on the server, a term kept from
  /// before that is switched off says nothing.
  Map<String, Object?>? _term(String workspaceId, Map<String, Object?> header) => switch (_business()) {
    final b? when demoFeatureRefusal(b, WorkspaceFeature.goodsDelivery, workspaceId: workspaceId) == null =>
      DocumentHandover.of(header).term?.toWire(),
    _ => null,
  };

  /// The copy of the delivery term the invoice of the draft [draftId] keeps, as entered; empty when what it is made from
  /// names none.
  String termOfInvoice(String workspaceId, String draftId, String subjectId, List<StandaloneLine> lines) {
    final named = ofDraft(workspaceId, draftId, subjectId, lines)?['term'];
    return DocumentHandover.of({DocumentHandover.termKey: named}).term?.text ?? '';
  }

  /// Line [n] of an answer: its way and what can be said of it.
  Map<String, Object?> _line(
    int n,
    StandaloneLine line,
    HandoverAddress? address,
    ({String from, String to}) way,
    ({Map<String, Object?> facts, GoodsSaleFacts? sale}) known,
    List<DemoHomeVatRecord> said,
  ) {
    final (:facts, :sale) = known;
    final customer = facts['customer_country']! as String, seller = facts['seller_country']! as String;
    final answer = goodsAbroadAnswer(
      customer: customer,
      treatment: facts['treatment']! as String,
      seller: seller,
      way: (from: way.from, to: way.to, said: said.any((r) => r.from == way.from && r.to == way.to)),
      codeOf: _code,
      abroad: sale == null ? null : (taxes: demoTaxReference(), regime: sale.regime, sale: sale),
    );
    final lacks = sale != null &&
        !answer.invoiced &&
        answer != GoodsAbroadAnswer.homeVat &&
        answer != GoodsAbroadAnswer.customerAbroad &&
        answer != GoodsAbroadAnswer.customerCountry;
    return {
    'line_id': line.lineId,
    'no': n,
    'from': way.from,
    'to': way.to,
    'address_id': address?.addressId,
    'answer': answer.word,
    if (lacks)
      'missing': [
        for (final fact in goodsFreeMissing(
          customer: customer, seller: seller, from: way.from, to: way.to, sale: sale, taxes: demoTaxReference(), //
        ))
          fact.word,
      ],
    };
  }

  static Map<String, Object?> _json(DemoHomeVatRecord r) => {
    'id': r.id,
    'from': r.from,
    'to': r.to,
    'sender': r.sender.wire,
    'reason': r.reason,
    'on': r.on.toIso8601String().substring(0, 10),
    'by': r.by,
  };

  /// What the answer [answer] stops, in the names a refusal uses: the customer's country once, everything else by its line.
  static List<String> missing(Map<String, Object?>? answer) => {
    for (final l in (answer?['lines'] as List<Object?>? ?? const []).cast<Map<String, Object?>>())
      ...switch (GoodsAbroadAnswer.of(l['answer']! as String)) {
        final answer when answer.invoiced => const <String>[],
        GoodsAbroadAnswer.customerCountry => const ['goods_customer_country'],
        GoodsAbroadAnswer.customerAbroad => ['line_${l['no']}_goods_cross_border'],
        final other => ['line_${l['no']}_goods_${other.word}'],
      },
  }.toList();

  /// The answer for the goods of the invoice draft [draftId] with [lines] for [subjectId]: with the addresses and records of
  /// what it is made from, and of the customer alone when it is written free.
  Map<String, Object?>? ofDraft(String workspaceId, String draftId, String subjectId, List<StandaloneLine> lines) {
    final origin = origins[draftId];
    final made = switch (origin) {
      (quoteId: _, orderId: final id?) => orderOf(id, inForce: true),
      (quoteId: final id?, orderId: _) => quoteOf(id, inForce: true),
      _ => null,
    };
    return answer(
      workspaceId,
      made ?? (subjectId: subjectId, header: const {}, lines: lines, quoteId: null, orderId: null),
      onDay: true,
      deposit: deposits.contains(draftId),
      free: made == null,
    );
  }

  /// Keeps on the invoice [invoiceId] the records its draft [draftId] rests on.
  void issued(String workspaceId, String draftId, String invoiceId, String subjectId, List<StandaloneLine> lines) {
    final answer = ofDraft(workspaceId, draftId, subjectId, lines);
    if (answer == null) return;
    final home = answer['seller_country'];
    // goods that stay at home rest on no record, whatever was said of another way before
    final ways = {
      for (final l in (answer['lines']! as List<Object?>).cast<Map<String, Object?>>())
        if (l['from'] != home || l['to'] != home) (l['from'], l['to']),
    };
    ofInvoice[invoiceId] = [
      for (final s in (answer['said']! as List<Object?>).cast<Map<String, Object?>>())
        if (ways.contains((s['from'], s['to']))) records.firstWhere((r) => r.id == s['id']),
    ];
  }

  /// Refuses somebody who has none of the [rights] in the business [workspaceId], as the server does.
  void _require(String workspaceId, List<WorkspacePermission> rights) {
    final business = _business();
    if (business == null) return;
    if (!_holds(business, workspaceId, rights)) {
      throw const PostgrestException(message: 'you may not do this', code: DkCode.dkn01);
    }
    final off = demoFeatureRefusal(business, WorkspaceFeature.invoicing, workspaceId: workspaceId);
    if (off != null) throw off;
  }

  /// Whether the visitor holds one of the [rights] in the business [workspaceId]. The question whether a function is on does
  /// not answer that: it looks at a right only where the function is off.
  bool _holds(FakeWorkspaceRepository business, String workspaceId, List<WorkspacePermission> rights) {
    final space = business.target(workspaceId);
    return space != null && rights.any(effectivePermissions(business.myMember, space).contains);
  }

  @override
  Future<GoodsAbroadFacts?> facts(String workspaceId, String subjectId) async {
    _require(workspaceId, const [WorkspacePermission.issueInvoices]);
    return GoodsAbroadFacts.of(_facts(workspaceId, subjectId));
  }

  @override
  Future<List<GoodsHomeVatSaid>> saidOnInvoice(String workspaceId, String invoiceId) async {
    _require(workspaceId, const [WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances]);
    return GoodsAbroad.saidOf([for (final r in ofInvoice[invoiceId] ?? const <DemoHomeVatRecord>[]) _json(r)]);
  }

  Never _refuse(String detail) =>
      throw PostgrestException(message: 'goods abroad: $detail', code: DkCode.dkq24, details: detail);

  @override
  Future<void> sayHomeVat(
    GoodsDocument document, {
    required String from,
    required String to,
    required GoodsSender? sender,
    required String reason,
  }) async {
    _require(document.workspaceId, const [WorkspacePermission.issueInvoices]);
    final business = _business();
    final read = document.isOrder ? orderOf : quoteOf;
    final revision =
        read(document.id, inForce: false) ??
        (throw const PostgrestException(message: 'unknown document', code: DkCode.dkq01));
    if (sender == null) _refuse('sender');
    final why = reason.trim();
    if (why.length < 3 || why.length > 500) _refuse('reason');
    final lines = answer(document.workspaceId, revision)?['lines'] as List<Object?>? ?? const [];
    if (!lines.cast<Map<String, Object?>>().any((l) => l['from'] == from && l['to'] == to)) _refuse('way');
    final before = _said(revision.quoteId, revision.orderId).where((r) => r.from == from && r.to == to).firstOrNull;
    // said again in the same words it adds nothing
    if (before != null && before.sender == sender && before.reason == why) return;
    final now = _clock();
    records.add((
      id: 'demo-home-vat-${records.length + 1}',
      quoteId: document.isOrder ? null : document.id,
      orderId: document.isOrder ? document.id : null,
      from: from,
      to: to,
      sender: sender,
      reason: why,
      on: DateTime(now.year, now.month, now.day),
      by: business?.nameOf(business.myMember.id) ?? '',
    ));
  }

  @override
  Future<void> giveCountry(GoodsDocument document, String country, {String? addressId}) async {
    final (:workspaceId, :subjectId, isOrder: _, id: _) = document;
    final customer = _customer(workspaceId, subjectId);
    final owner = addressId == null ? customer.owner : _Owner.billing;
    if (owner != _Owner.person && !_may(workspaceId, owner)) {
      throw const PostgrestException(message: 'not allowed', code: DkCode.dkn01);
    }
    final code = _code(country);
    if (!PostalGeography.countries.any((c) => c.code == code)) _refuse('country');
    if (addressId != null) return customers!().addresses.giveCountry(workspaceId, addressId, code);
    if (customer.country.isNotEmpty) return;
    switch (owner) {
      case _Owner.billing:
        customers!().giveCountry(workspaceId, subjectId, code);
      case _Owner.identity:
        final business = _business()!;
        final kept = business.managedIdentities[subjectId] ??
            business.otherMembers.firstWhere((m) => m.id == subjectId).managedIdentity;
        business.managedIdentities[subjectId] = kept.copyWith(countryCode: code);
      case _Owner.person:
        _refuse('own_profile');
    }
  }
}
