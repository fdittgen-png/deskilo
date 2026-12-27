// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's answer to "who is here already": its own customers, teachers and suppliers, compared by the same facts.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/money/domain/billing_customer.dart';
import '../../../features/money/providers/billing_customer_providers.dart';
import '../../../features/money/providers/supplier_providers.dart';
import '../../../features/sessions/providers/session_resource_providers.dart';
import '../../../features/workspace/domain/same_person.dart';

/// Compares the facts of a form with the records of the Demo, and keeps the pairs told apart only by not failing: a new
/// visit starts afresh.
class DemoSamePerson implements SamePersonPort {
  const DemoSamePerson(this._ref);

  final Ref _ref;

  /// A text as it is compared: small letters, without spaces and signs.
  static String _clean(String text) => text.toLowerCase().replaceAll(RegExp(r'[\s.\-/()]'), '');

  /// The name a form holds, in one or in several fields.
  static String _nameOf(PersonFacts f) => _clean(f.name.isNotEmpty ? f.name : '${f.firstName}${f.lastName}');

  /// The first fact in which [given] and [held] agree, as the server names it; null when none does.
  static String? _reason(PersonFacts given, PersonFacts held) {
    bool same(String a, String b) => _clean(a).isNotEmpty && _clean(a) == _clean(b);
    final name = _nameOf(given) == _nameOf(held) && _nameOf(given).isNotEmpty || same(given.company, held.company);
    if (same(given.vatId, held.vatId)) return 'vat_id';
    if (same(given.legalId, held.legalId)) return 'legal_id';
    if (same(given.email, held.email)) return 'email';
    if (same(given.phone, held.phone)) return 'phone';
    if (name && same(given.postalCode, held.postalCode)) return 'name_postal_code';
    return name ? 'name' : null;
  }

  @override
  Future<SamePersonAnswer> ask(String workspaceId, PersonFacts facts) async {
    final asCompany = !facts.isPerson && facts.company.trim().isNotEmpty;
    final customers = await _ref.read(billingCustomerRepositoryProvider).fetch(workspaceId);
    final teachers = await _ref.read(sessionResourceRepositoryProvider).practitioners(workspaceId);
    final suppliers = await _ref.read(supplierRepositoryProvider).fetchSuppliers(workspaceId);
    final hits = [
      for (final c in customers)
        if (_reason(facts, _factsOf(c.draft)) case final reason?)
          _hit(c.isCustomer ? PersonHitKind.customer : PersonHitKind.member, c.subjectId, c.displayName, reason,
              archived: c.archived,
              relation: switch ((asCompany, c.isCustomer && c.draft.company.trim().isNotEmpty)) {
                (true, false) => PersonHitRelation.contactOf,
                (false, true) => PersonHitRelation.worksFor,
                _ => PersonHitRelation.same,
              }),
      for (final t in teachers)
        if (_reason(facts, PersonFacts(name: t.displayName)) case final reason?)
          _hit(PersonHitKind.teacher, t.id, t.displayName, reason, archived: t.retired),
      for (final s in suppliers)
        if (_reason(facts, PersonFacts(name: s.name, company: s.name, vatId: s.taxIdEntered)) case final reason?)
          _hit(PersonHitKind.supplier, s.id, s.name, reason, archived: !s.isActive),
    ]..sort((a, b) => a.strength.index.compareTo(b.strength.index));
    return (hits: hits.take(_atMost).toList(), more: hits.length > _atMost);
  }

  /// As many as the server names.
  static const _atMost = 10;

  /// What a customer of the Demo is found by.
  static PersonFacts _factsOf(BillingPartyDraft d) => PersonFacts(
    firstName: d.firstName,
    lastName: d.lastName,
    company: d.company,
    vatId: d.vatId,
    legalId: d.legalId,
    email: d.email,
    phone: d.phone,
    postalCode: d.postalCode,
  );

  /// One record of the Demo as a hit, as sure as [reason] makes it.
  static PersonHit _hit(PersonHitKind kind, String id, String name, String reason,
          {required bool archived, PersonHitRelation relation = PersonHitRelation.same}) =>
      PersonHit(
        kind: kind,
        id: id,
        name: name,
        reason: reason,
        relation: relation,
        archived: archived,
        strength: switch (reason) {
          'name' => PersonHitStrength.nameOnly,
          'phone' || 'name_postal_code' => PersonHitStrength.couldBe,
          _ => PersonHitStrength.probably,
        },
      );

  @override
  Future<void> tellApart(
    String workspaceId, {
    required PersonHitKind kind,
    required String id,
    required List<PersonHit> others,
    required String requestId,
  }) async {}
}
