// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's answer to "who is here already": its own customers, teachers and suppliers, compared by the same facts.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/workspace/domain/member.dart' show MemberStatus;
import '../../people/same_person.dart';
import '../routing/demo_routing_features.dart'
    show
        billingCustomerRepositoryProvider,
        profileRepositoryProvider,
        supplierRepositoryProvider,
        workspaceRepositoryProvider;

/// The members of [workspaceId] in the Demo, as a form can find them.
Future<List<({String id, PersonFacts facts, bool left})>> demoMembersToCompare(Ref ref, String workspaceId) async {
  final members = [
    for (final m in await ref.read(workspaceRepositoryProvider).fetchMembers(workspaceId))
      if (m.workspaceId == workspaceId) m,
  ];
  final profiles = {
    for (final p in await ref.read(profileRepositoryProvider).fetchProfiles(workspaceId, [for (final m in members) m.userId])) p.id: p,
  };
  return [
    for (final m in members)
      if (profiles[m.userId]?.displayName ?? m.managedName case final name when name.isNotEmpty)
        (id: m.id, facts: PersonFacts(name: name), left: m.status == MemberStatus.exited),
  ];
}

/// Compares the facts of a form with the records of the Demo, and keeps the pairs told apart only by not failing: a new
/// visit starts afresh.
class DemoSamePerson implements SamePersonPort {
  const DemoSamePerson(this._ref, {required this.teachersOf, this.membersOf = _nobody});

  final Ref _ref;

  /// The teachers of a business of the Demo.
  final Future<List<({String id, String name, bool retired})>> Function(String workspaceId) teachersOf;

  /// The members of a business of the Demo, by the name and the address of their account.
  final Future<List<({String id, PersonFacts facts, bool left})>> Function(String workspaceId) membersOf;

  static Future<List<({String id, PersonFacts facts, bool left})>> _nobody(String workspaceId) async => const [];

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
    final teachers = await teachersOf(workspaceId);
    final suppliers = await _ref.read(supplierRepositoryProvider).fetchSuppliers(workspaceId);
    final hits = [
      ...await _membersLike(workspaceId, facts, asCompany: asCompany, but: {for (final c in customers) c.subjectId}),
      for (final c in customers)
        if (_reason(
          facts,
          PersonFacts(
            firstName: c.draft.firstName,
            lastName: c.draft.lastName,
            company: c.draft.company,
            vatId: c.draft.vatId,
            legalId: c.draft.legalId,
            email: c.draft.email,
            phone: c.draft.phone,
            postalCode: c.draft.postalCode,
          ),
        ) case final reason?)
          _hit(c.isCustomer ? PersonHitKind.customer : PersonHitKind.member, c.subjectId, c.displayName, reason,
              archived: c.archived,
              relation: switch ((asCompany, c.isCustomer && c.draft.company.trim().isNotEmpty)) {
                (true, false) => PersonHitRelation.contactOf,
                (false, true) => PersonHitRelation.worksFor,
                _ => PersonHitRelation.same,
              }),
      for (final t in teachers)
        if (_reason(facts, PersonFacts(name: t.name)) case final reason?)
          _hit(PersonHitKind.teacher, t.id, t.name, reason, archived: t.retired),
      for (final s in suppliers)
        if (_reason(facts, PersonFacts(name: s.name, company: s.name, vatId: s.taxIdEntered)) case final reason?)
          _hit(PersonHitKind.supplier, s.id, s.name, reason, archived: !s.isActive),
    ]..sort((a, b) => a.strength.index.compareTo(b.strength.index));
    return (hits: hits.take(_atMost).toList(), more: hits.length > _atMost);
  }

  /// The members with [facts]. Whoever is in [but] has an address for invoices and is compared with that one.
  Future<List<PersonHit>> _membersLike(
    String workspaceId,
    PersonFacts facts, {
    required bool asCompany,
    required Set<String> but,
  }) async => [
    for (final m in await membersOf(workspaceId))
      if (!but.contains(m.id))
        if (_reason(facts, m.facts) case final reason?)
          _hit(
            m.left ? PersonHitKind.formerMember : PersonHitKind.member,
            m.id,
            m.facts.name,
            reason,
            archived: false,
            relation: asCompany ? PersonHitRelation.contactOf : PersonHitRelation.same,
          ),
  ];

  /// As many as the server names.
  static const _atMost = 10;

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
