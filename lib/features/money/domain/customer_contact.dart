// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The persons a business knows at one of its billing customers, and the one an
// order names as the person to talk to. A contact is kept with the customer
// (a name, a function, an e-mail, a phone, a note, one of them the preferred
// one); an order holds its own copy of the person it names, so a contact
// changed or erased later moves no order. The server decides what a contact
// may hold and which persons an order may name; this side reads its answers.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// One person a business knows at one of its billing customers.
@immutable
class CustomerContact {
  const CustomerContact({
    required this.id,
    required this.subjectId,
    required this.name,
    this.function = '',
    this.email = '',
    this.phone = '',
    this.note = '',
    this.preferred = false,
    this.retired = false,
    this.revision = 1,
  });

  /// Reads a contact as `customer_contacts_v1` and the commands answer it.
  factory CustomerContact.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'customer_contacts');
    return CustomerContact(
      id: r.string('id'),
      subjectId: r.string('subject_id'),
      name: r.stringOr('name'),
      function: r.stringOr('function'),
      email: r.stringOr('email'),
      phone: r.stringOr('phone'),
      note: r.stringOr('note'),
      preferred: r.isTrue('preferred'),
      retired: r.isTrue('retired'),
      revision: r.intOrNull('revision') ?? 1,
    );
  }

  final String id;

  /// The customer the person is a contact of.
  final String subjectId;
  final String name;

  /// What the person does at the customer, in the business's own words; empty when none is said.
  final String function;
  final String email;
  final String phone;
  final String note;

  /// The contact offered first for a new order of the customer; at most one per customer.
  final bool preferred;

  /// Kept, and still named by the orders that name it, but offered for nothing new.
  final bool retired;

  /// The revision a change is sent at, so a change made meanwhile by someone else is not overwritten.
  final int revision;
}

/// What is written of a contact: a new one of [subjectId] ([id] null), or the changes of [id] at [revision].
@immutable
class CustomerContactDraft {
  const CustomerContactDraft({
    this.id,
    required this.subjectId,
    this.revision,
    required this.name,
    this.function = '',
    this.email = '',
    this.phone = '',
    this.note = '',
    this.preferred = false,
  });

  final String? id;
  final String subjectId;

  /// The revision the editor read; null sends none (a new contact).
  final int? revision;
  final String name;
  final String function;
  final String email;
  final String phone;
  final String note;
  final bool preferred;

  /// The contact as `customer_contact_save_v1` takes it: a new one names its customer, a change its id and revision.
  Map<String, Object?> toWire() => {
    if (id case final id?) 'id': id else 'subject_id': subjectId,
    'revision': ?revision,
    'name': name.trim(),
    'function': function.trim(),
    'email': email.trim(),
    'phone': phone.trim(),
    'note': note.trim(),
    'preferred': preferred,
  };
}

/// The copy of a person an order holds as its contact: the contact of the customer it was copied from ([contactId]),
/// or none for a person typed on the order.
@immutable
class OrderContact {
  const OrderContact({this.contactId, required this.name, this.email = '', this.phone = ''});

  /// Reads the header key `contact`; null when the order names nobody, or names it in a shape this app does not know.
  static OrderContact? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final r = JsonReader.of(raw, context: 'order contact');
    final name = r.stringOr('name');
    if (name.trim().isEmpty) return null;
    return OrderContact(
      contactId: r.stringOrNull('contact_id'),
      name: name,
      email: r.stringOr('email'),
      phone: r.stringOr('phone'),
    );
  }

  final String? contactId;
  final String name;
  final String email;
  final String phone;

  /// The copy as the header key `contact` carries it. The server takes a contact's own values for an id it holds.
  Map<String, Object?> toWire() => {'contact_id': contactId, 'name': name, 'email': email, 'phone': phone};
}

/// Where a person an order may name comes from.
enum OrderContactSource {
  /// One of the customer's contacts.
  contact,

  /// A person shown on the published card of the business the customer is linked to.
  card,
}

/// One person an order of a customer may name, as `order_contact_suggestions_v1` answers it.
@immutable
class OrderContactSuggestion {
  const OrderContactSuggestion({
    required this.source,
    this.contactId,
    required this.name,
    this.function = '',
    this.email = '',
    this.phone = '',
    this.preferred = false,
  });

  /// Reads one suggestion; a source this app does not know reads as a card's, which carries the least.
  factory OrderContactSuggestion.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'order contact suggestion');
    return OrderContactSuggestion(
      source: r.stringOrNull('source') == 'contact' ? OrderContactSource.contact : OrderContactSource.card,
      contactId: r.stringOrNull('contact_id'),
      name: r.stringOr('name'),
      function: r.stringOr('function'),
      email: r.stringOr('email'),
      phone: r.stringOr('phone'),
      preferred: r.isTrue('preferred'),
    );
  }

  final OrderContactSource source;

  /// The customer's contact, for a suggestion of [OrderContactSource.contact].
  final String? contactId;
  final String name;
  final String function;
  final String email;
  final String phone;

  /// The customer's preferred contact, offered first.
  final bool preferred;

  /// The copy an order naming this person holds: a card's person has no id and only its name.
  OrderContact toOrderContact() => OrderContact(contactId: contactId, name: name, email: email, phone: phone);
}

/// Reads and keeps the contacts of a business's customers, and answers whom an order of a customer may name.
abstract interface class CustomerContactRepository {
  /// Every contact of [subjectId], retired ones included: the ones in use first, the preferred one first.
  Future<List<CustomerContact>> contacts(String workspaceId, String subjectId);

  /// A new contact or the changes of one; answers the contact as saved.
  Future<CustomerContact> save(String workspaceId, CustomerContactDraft draft, {required String requestId});

  /// Retires the contact [id], or brings it back.
  Future<void> setRetired(String workspaceId, String id, {required bool retired, required String requestId});

  /// Erases the contact [id]: its data is gone; orders keep their own copy.
  Future<void> erase(String workspaceId, String id, {required String requestId});

  /// The persons an order of [subjectId] may name, in the order the server offers them.
  Future<List<OrderContactSuggestion>> suggestions(String workspaceId, String subjectId);
}
