// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 A2 -- a billing customer: someone the business invoices, with or
// without an account. This is the seller's record of who is billed (billed name
// or company, postal identity, tax identifiers, delivery contact), kept apart
// from the login contact and from any profile; an invoice issued to it keeps its
// own immutable snapshot. Pure Dart: the rules a form checks before it sends are
// here, and the server's own refusals come back as [BillingCustomerRefusal].
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/failure/app_failure.dart';
import '../../../core/parties/customer_capacity.dart';
import 'customer_address.dart';
import 'customer_group.dart';
import 'customer_vat_number.dart';
import 'former_member_facts.dart';
import 'invoice_client_block.dart' show nameOnInvoice;
import 'payment_method.dart';
import 'sales_policy.dart';

// a customer's group and usual method are part of what a billing party answers, and its other addresses come with the same
// repository, so its readers need no second import for them
export 'customer_address.dart' show CustomerAddress, CustomerAddressDraft, CustomerAddressRepository, validateCustomerAddress;
export 'customer_group.dart' show CustomerGroup, CustomerGroupRepository, OfferedCustomerGroups, validateCustomerGroup;
export 'customer_vat_number.dart'
    show
        CustomerVatId,
        CustomerVatNumber,
        CustomerVatNumberRepository,
        CustomerVatNumbers,
        bareVatId,
        vatIdAmong,
        vatIdPrefix,
        vatIdSoldWith;
export 'former_member_facts.dart' show FormerMemberFacts, FormerMemberRecord;
export 'payment_method.dart' show PaymentMethod;

/// What a customer is billed under, and how to reach them.
class BillingPartyDraft {
  const BillingPartyDraft({
    this.courtesy = '',
    this.firstName = '',
    this.lastName = '',
    this.company = '',
    this.street = '',
    this.postalCode = '',
    this.city = '',
    this.subdivision = '',
    this.countryCode = '',
    this.vatId = '',
    this.legalId = '',
    this.email = '',
    this.phone = '',
  });

  final String courtesy;
  final String firstName;
  final String lastName;
  final String company;
  final String street;
  final String postalCode;
  final String city;
  final String subdivision;
  final String countryCode;
  final String vatId;
  final String legalId;
  final String email;
  final String phone;

  /// The wire object of the server's `billing_party_clean`: every field, as text.
  Map<String, String> toWire() => {
    'courtesy': courtesy.trim(),
    'first_name': firstName.trim(),
    'last_name': lastName.trim(),
    'company': company.trim(),
    'street': street.trim(),
    'postal_code': postalCode.trim(),
    'city': city.trim(),
    'subdivision': subdivision.trim(),
    'country_code': countryCode.trim().toUpperCase(),
    'vat_id': vatId.trim(),
    'legal_id': legalId.trim(),
    'email': email.trim(),
    'phone': phone.trim(),
  };
}

/// A billing customer as the business reads it.
class BillingParty {
  const BillingParty({
    required this.subjectId,
    required this.revision,
    required this.draft,
    this.status = customerOnly,
    this.capacity,
    this.archived = false,
    this.paymentMethod,
    this.oneTime = false,
    this.group,
    this.formerMember = false,
    this.leftOn,
  });

  /// The status of a subject that is billed and nothing else: no login, no
  /// membership.
  static const customerOnly = 'customer';

  /// Tolerant of a field a later server adds; a missing one reads as empty.
  factory BillingParty.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'billing customer');
    final capacity = r.stringOrNull('capacity');
    return BillingParty(
      subjectId: r.string('subject_id'),
      revision: r.integer('revision'),
      status: r.stringOr('status', 'customer'),
      capacity: CustomerCapacity.fromWire(capacity)?.name,
      draft: BillingPartyDraft(
        courtesy: r.stringOr('courtesy'),
        firstName: r.stringOr('first_name'),
        lastName: r.stringOr('last_name'),
        company: r.stringOr('company'),
        street: r.stringOr('street'),
        postalCode: r.stringOr('postal_code'),
        city: r.stringOr('city'),
        subdivision: r.stringOr('subdivision'),
        countryCode: r.stringOr('country_code'),
        vatId: r.stringOr('vat_id'),
        legalId: r.stringOr('legal_id'),
        email: r.stringOr('email'),
        phone: r.stringOr('phone'),
      ),
      archived: r.isTrue('archived'),
      paymentMethod: PaymentMethod.fromWire(r.stringOrNull('payment_method')),
      oneTime: r.isTrue('one_time'),
      group: switch (r.raw('group')) {
        final Map<Object?, Object?> group => CustomerGroup.fromJson(group),
        _ => null,
      },
      formerMember: r.isTrue('former_member'),
      // a day without a time: read as it is written, in no zone
      leftOn: DateTime.tryParse(r.stringOrNull('left_on') ?? ''),
    );
  }

  /// The group the business sorts the customer into. Null: none (or a server before the groups).
  final CustomerGroup? group;

  /// A customer an order made for someone met once: no picker offers it and the customer list leaves it out until
  /// the seller keeps it. False from a server before one-time customers.
  final bool oneTime;

  /// How the customer usually pays; a new order of the customer takes it. Null: none is said (or a server before it).
  final PaymentMethod? paymentMethod;

  /// #4642 -- archived: offered for nothing new; its documents keep naming it (1102).
  final bool archived;

  /// The seller-local financial subject (`members.id`): what invoices and the
  /// ledger key on.
  final String subjectId;

  /// The revision the editor read: an edit is refused when it has moved.
  final int revision;
  final BillingPartyDraft draft;

  /// `customer` for a billing-only subject.
  final String status;

  /// A billing customer proper; false for a member that chose a billing
  /// identity.
  bool get isCustomerOnly => status == customerOnly;

  /// Left as a member and stayed a customer. False from a server that kept nobody who left, and while somebody who left
  /// waits to come back.
  final bool formerMember;

  /// The day the membership of a [formerMember] ended; null when the server does not know it.
  final DateTime? leftOn;

  /// Until when a [formerMember] was a member, for the line that says so; null for anybody else.
  ({DateTime? until})? get wasMember => formerMember ? (until: leftOn) : null;

  /// A customer who is no member today: a billing customer proper, somebody who left, and one who asks to come back.
  bool get isCustomer => status != 'active' && status != 'paused';

  /// Whether the business keeps a billing record of its own for them, as the server judges it (`customer_record_kept`):
  /// a customer, also one who left as a member, and an active or paused member who has one. Other addresses, a group and article codes hang on it.
  bool get keepsRecord => isCustomerOnly || formerMember || status == 'active' || status == 'paused';

  /// `business`, `consumer`, or null while nobody stated it.
  final String? capacity;

  /// The person whom the business may book into a class or an appointment, by their own name, as the server judges it
  /// (`session_bookable`): a customer who is kept and not archived. Null for anybody else, and for a company alone, which
  /// attends nothing.
  String? get bookablePerson {
    final person = '${draft.firstName.trim()} ${draft.lastName.trim()}'.trim();
    return isCustomerOnly && !archived && !oneTime && person.isNotEmpty ? person : null;
  }

  /// The company, else the person with the family name in capitals: every list writes a customer as the invoice does.
  String get displayName =>
      nameOnInvoice(firstName: draft.firstName, lastName: draft.lastName, company: draft.company);
}

/// Those of [customers] who can still be billed and of whom nobody has said whether they buy as a consumer or as a
/// professional. None while [usualKind], what the legal identity states for every customer, says it.
List<BillingParty> customersWithoutKind(List<BillingParty> customers, {required String usualKind}) =>
    CustomerCapacity.fromWire(usualKind) != null
    ? const []
    : [
        for (final c in customers)
          if (c.capacity == null && c.keepsRecord && !c.archived && !c.oneTime) c,
      ];

/// A problem a form shows under its own field.
enum BillingPartyProblem {
  nameMissing,
  countryInvalid,
  vatIdInvalid,
  emailInvalid,
}

final RegExp _country = RegExp(r'^[A-Za-z]{2}$');
final RegExp _vat = RegExp(r'^[A-Za-z]{2}[A-Za-z0-9+*.]{2,14}$');
final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Where [validateBillingParty] reports a missing name, a company's or a person's.
const billingPartyNameProblem = 'company';

/// The rules a draft passes before it is sent. Pure: nothing here asks the
/// server. A VAT number is checked for shape only; it is never treated as
/// verified.
Map<String, BillingPartyProblem> validateBillingParty(BillingPartyDraft d) {
  final problems = <String, BillingPartyProblem>{};
  if (d.company.trim().isEmpty &&
      d.firstName.trim().isEmpty &&
      d.lastName.trim().isEmpty) {
    problems[billingPartyNameProblem] = BillingPartyProblem.nameMissing;
  }
  final country = d.countryCode.trim();
  if (country.isNotEmpty && !_country.hasMatch(country)) {
    problems['country'] = BillingPartyProblem.countryInvalid;
  }
  final vat = d.vatId.replaceAll(' ', '');
  if (vat.isNotEmpty && !_vat.hasMatch(vat)) {
    problems['vat'] = BillingPartyProblem.vatIdInvalid;
  }
  final email = d.email.trim();
  if (email.isNotEmpty && !_email.hasMatch(email)) {
    problems['email'] = BillingPartyProblem.emailInvalid;
  }
  return problems;
}

/// Why the server refused, as the screen can say it.
enum BillingCustomerRefusalKind {
  /// The caller lacks the right (or is an assistant): nothing was written.
  notAllowed,

  /// The record changed since it was read.
  stale,

  /// The customer is not (or no longer) one of this business's.
  unknownCustomer,

  /// The server asked for a name or a company.
  nameNeeded,

  /// An archived customer is brought back before they become a member.
  archived,

  /// A customer met once is kept before they become a member.
  metOnce,

  /// Somebody has access to the customer's invoices, and nobody said whether it stays once they are a member.
  accessUnanswered,

  /// Somebody who is still a member is not kept as a former one.
  notLeft,

  /// Whoever left had their data erased and is not made a customer.
  erased,

  /// Anything else: shown with the screen's own sentence.
  other,
}

class BillingCustomerRefusal implements TypedRefusal {
  const BillingCustomerRefusal(this.kind, {this.cause});

  final BillingCustomerRefusalKind kind;
  final Object? cause;

  @override
  String toString() => 'BillingCustomerRefusal($kind)';
}

/// A draft that breaks a rule needing no server ([validateBillingParty]):
/// nothing was sent; [problems] say which fields.
class BillingDraftInvalid implements TypedRefusal {
  const BillingDraftInvalid(this.problems);

  final Map<String, BillingPartyProblem> problems;

  @override
  String toString() => 'BillingDraftInvalid(${problems.keys.join(', ')})';
}

/// The seller's billing customers (RPCs of 0821).
abstract class BillingCustomerRepository {
  /// The groups the business sorts these customers into.
  CustomerGroupRepository get groups;

  /// The addresses kept for these customers beside the one each is billed at.
  CustomerAddressRepository get addresses;

  /// The VAT numbers these customers have in other countries, beside the first one of each record.
  CustomerVatNumberRepository get vatNumbers;

  /// Whether these customers, their groups and the business allow partial deliveries.
  SalesPolicyRepository get policies;

  /// The business's billing customers and the members that chose a billing
  /// identity; empty for a business that has none.
  ///
  /// The one-time customers (made by an order for someone met once) are left
  /// out unless [includeOneTime] asks for them, for whoever names an order's
  /// customer rather than offers one to choose.
  Future<List<BillingParty>> fetch(String workspaceId, {bool includeOneTime = false});

  /// Makes the one-time customer [subjectId] a regular one: listed and
  /// offered as any customer. Keeping a regular customer changes nothing.
  Future<void> keepOneTime(String workspaceId, String subjectId);

  /// Creates a billing customer with no account; returns its subject id.
  /// [capacity] (`business` or `consumer`) needs the right to issue invoices.
  /// Once per [requestId] (1099): the same id again answers the first
  /// customer and makes none; the same id with other content is refused.
  Future<String> create(
    String workspaceId,
    BillingPartyDraft draft, {
    required String requestId,
    String? capacity,
  });

  /// #4642 -- archives [subjectId] ([archived] true) or takes it back, when the
  /// stored revision is still [expectedRevision] (1102).
  Future<void> archive(
    String workspaceId,
    String subjectId, {
    required bool archived,
    required int expectedRevision,
  });

  /// Makes the customer [subjectId] a member of the business, when the stored revision is still [expectedRevision]: their
  /// number, invoices, passes and bookings stay on them, and so does the billing record. [keepAccess] says whether whoever
  /// has access to the invoices keeps it; null where nobody was asked, and the server refuses with
  /// [BillingCustomerRefusalKind.accessUnanswered] when somebody has it. The same [requestId] again answers the first time.
  Future<void> becomeMember(
    String workspaceId,
    String subjectId, {
    required int expectedRevision,
    required String requestId,
    bool? keepAccess,
  });

  /// What decides whether the member [memberId], who leaves or left, is proposed as a customer.
  Future<FormerMemberFacts> formerMemberFacts(String workspaceId, String memberId);

  /// Keeps [memberId], who left, as a customer on the same record, when the billing record is still at [expectedRevision]
  /// (0: there was none). True when a validator still decides the leaving: the choice then waits with it. The same
  /// [requestId] again answers the first time.
  Future<bool> staysCustomer(
    String workspaceId,
    String memberId, {
    required int expectedRevision,
    required String requestId,
  });

  /// Edits the fields of [draft] on [subjectId], when the stored revision is
  /// still [expectedRevision].
  Future<BillingParty> save(
    String workspaceId,
    String subjectId,
    BillingPartyDraft draft, {
    required int expectedRevision,
    String? capacity,
  });

  /// Sets how [subjectId] usually pays to [method], or to none (null); a new order of the customer takes it. Needs
  /// sales orders on and the right to manage the billing customers.
  Future<void> setPaymentMethod(String workspaceId, String subjectId, PaymentMethod? method);
}
