// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who is here already: the question a form asks before it makes a second record of the same person or company, and the
// answer. A hit is a question to the reader, never a decision, and holds only what they read anyway.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// What a form holds of the person or company it is about to make.
class PersonFacts {
  const PersonFacts({
    this.name = '',
    this.firstName = '',
    this.lastName = '',
    this.company = '',
    this.vatId = '',
    this.legalId = '',
    this.email = '',
    this.phone = '',
    this.postalCode = '',
    this.country = '',
    this.isPerson = false,
  });

  /// The name of a form that has one field for it.
  final String name;
  final String firstName;
  final String lastName;
  final String company;
  final String vatId;
  final String legalId;
  final String email;
  final String phone;
  final String postalCode;
  final String country;

  /// Whether the form makes a person even when a company is named: a member's invoices may name one.
  final bool isPerson;

  /// What is sent: only the fields that were filled in.
  Map<String, String> toWire() => {
    for (final (key, value) in [
      ('name', name),
      ('first_name', firstName),
      ('last_name', lastName),
      ('company', company),
      ('vat_id', vatId),
      ('legal_id', legalId),
      ('email', email),
      ('phone', phone),
      ('postal_code', postalCode),
      ('country_code', country),
    ])
      if (value.trim().isNotEmpty) key: value.trim(),
    if (isPerson) 'party': 'person',
  };

  /// Whether something is filled in that a person can be found by; a postal code or a country alone is not.
  bool get countsForSomething =>
      [name, firstName, lastName, company, vatId, legalId, email, phone].any((v) => v.trim().isNotEmpty);

  /// The facts as one text, by which two questions are compared.
  String get key => (toWire().entries.map((e) => '${e.key}=${e.value}').toList()..sort()).join('\n');
}

/// What a record that was found is.
enum PersonHitKind {
  customer('customer'),
  client('client'),
  member('member'),
  formerMember('former_member'),
  teacher('teacher'),
  supplier('supplier'),
  customerContact('customer_contact'),
  supplierContact('supplier_contact');

  const PersonHitKind(this.wire);

  final String wire;

  /// Whether the record is one of the members' list, whose id is the same for a member, a customer and a client.
  bool get isPersonRecord => index <= formerMember.index;
}

/// How sure the comparison is.
enum PersonHitStrength { probably, couldBe, nameOnly }

/// How the record stands to what the form makes: the same, or a person beside a company.
enum PersonHitRelation { same, worksFor, contactOf }

/// One record that is, or could be, the person or company of the form.
class PersonHit {
  const PersonHit({
    required this.kind,
    required this.id,
    required this.name,
    this.relation = PersonHitRelation.same,
    this.strength = PersonHitStrength.probably,
    this.reason = '',
    this.since,
    this.until,
    this.archived = false,
    this.invoices,
    this.roles = const {},
    this.of,
  });

  /// One hit of the answer; null for a kind this app does not know yet.
  static PersonHit? fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'same_person_v1');
    final kind = PersonHitKind.values.where((k) => k.wire == r.string('kind')).firstOrNull;
    if (kind == null) return null;
    final map = json! as Map<Object?, Object?>;
    final of = map['of'];
    return PersonHit(
      kind: kind,
      id: r.string('id'),
      name: r.stringOr('name'),
      relation: switch (map['relation']) {
        'works_for' => PersonHitRelation.worksFor,
        'contact_of' => PersonHitRelation.contactOf,
        _ => PersonHitRelation.same,
      },
      strength: switch (map['strength']) {
        'probably' => PersonHitStrength.probably,
        'could_be' => PersonHitStrength.couldBe,
        _ => PersonHitStrength.nameOnly,
      },
      reason: r.stringOr('reason'),
      since: r.dateTimeOrNull('since'),
      until: r.dateTimeOrNull('until'),
      archived: map['archived'] == true,
      invoices: map['invoices'] as int?,
      roles: {for (final role in (map['roles'] as List<Object?>?) ?? const []) '$role'},
      of: of is Map ? of['name'] as String? : null,
    );
  }

  final PersonHitKind kind;
  final String id;
  final String name;
  final PersonHitRelation relation;
  final PersonHitStrength strength;

  /// The fact that agrees, as the server names it.
  final String reason;

  /// The day the record begins, and the day a membership ended.
  final DateTime? since;
  final DateTime? until;
  final bool archived;

  /// How many invoices there are; null for who may not know.
  final int? invoices;

  /// What the person is besides: customer, teacher, supplier.
  final Set<String> roles;

  /// Whose contact it is.
  final String? of;
}

/// The hits, and whether there are more of those the reader may see.
typedef SamePersonAnswer = ({List<PersonHit> hits, bool more});

/// Asks who is here already and remembers the answer "It is somebody else".
abstract interface class SamePersonPort {
  /// Who is, or could be, the one of [facts].
  Future<SamePersonAnswer> ask(String workspaceId, PersonFacts facts);

  /// Remembers that the record [id] of [kind] is none of [others]. The same [requestId] is answered once.
  Future<void> tellApart(
    String workspaceId, {
    required PersonHitKind kind,
    required String id,
    required List<PersonHit> others,
    required String requestId,
  });
}
