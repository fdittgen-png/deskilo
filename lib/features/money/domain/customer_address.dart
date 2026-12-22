// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An address a business keeps for a billing customer beside the one it is billed
// at: a warehouse, a second shop. One of them at most is the default for a
// delivery; an address is archived, never deleted. Pure Dart: the limits and the
// rules a form checks before it sends are here; the server decides again.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// The longest texts an address takes, as the server's table checks them.
abstract final class CustomerAddressLimits {
  static const label = 80;
  static const recipient = 200;
  static const street = 200;
  static const postalCode = 40;
  static const city = 120;
  static const phone = 60;
  static const note = 200;
}

/// The names of the fields a form shows a problem of an address under.
abstract final class CustomerAddressFields {
  static const label = 'label';
  static const recipient = 'recipient';
  static const street = 'street';
  static const postalCode = 'postalCode';
  static const city = 'city';
  static const phone = 'phone';
  static const note = 'note';
}

/// What an address says, as a form reads it and a save sends it.
class CustomerAddressDraft {
  const CustomerAddressDraft({
    this.label = '',
    this.recipient = '',
    this.street = '',
    this.postalCode = '',
    this.city = '',
    this.subdivision = '',
    this.countryCode = '',
    this.phone = '',
    this.note = '',
    this.defaultForDelivery = false,
  });

  /// The business's own word for the address.
  final String label;

  /// Who takes the goods there.
  final String recipient;
  final String street;
  final String postalCode;
  final String city;

  /// The region's code, where the country's addresses have one.
  final String subdivision;

  /// ISO 3166-1 alpha-2; empty: none is said.
  final String countryCode;
  final String phone;
  final String note;

  /// Taken first when goods are delivered to the customer.
  final bool defaultForDelivery;

  /// The object the server's save takes: every field, trimmed.
  Map<String, Object> toWire() => {
    'label': label.trim(),
    'recipient': recipient.trim(),
    'street': street.trim(),
    'postal_code': postalCode.trim(),
    'city': city.trim(),
    'subdivision': subdivision.trim(),
    'country_code': countryCode.trim().toUpperCase(),
    'phone': phone.trim(),
    'note': note.trim(),
    'default_for_delivery': defaultForDelivery,
  };
}

/// One address of a customer, as its list and its commands answer it.
class CustomerAddress {
  const CustomerAddress({
    required this.id,
    required this.subjectId,
    required this.draft,
    this.archived = false,
    this.revision = 1,
  });

  /// Tolerant of a field a later server adds; a missing text reads as empty.
  factory CustomerAddress.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'customer address');
    return CustomerAddress(
      id: r.string('id'),
      subjectId: r.string('subject_id'),
      draft: CustomerAddressDraft(
        label: r.stringOr('label'),
        recipient: r.stringOr('recipient'),
        street: r.stringOr('street'),
        postalCode: r.stringOr('postal_code'),
        city: r.stringOr('city'),
        subdivision: r.stringOr('subdivision'),
        countryCode: r.stringOr('country_code'),
        phone: r.stringOr('phone'),
        note: r.stringOr('note'),
        defaultForDelivery: r.isTrue('default_for_delivery'),
      ),
      archived: r.isTrue('archived'),
      revision: r.integer('revision'),
    );
  }

  final String id;

  /// The billing customer it is an address of.
  final String subjectId;
  final CustomerAddressDraft draft;

  /// Archived: offered for nothing new, and never the default.
  final bool archived;

  /// The revision the editor read: a change is refused when it has moved.
  final int revision;
}

/// Why a change of an address was not made.
enum CustomerAddressProblem {
  /// The label is missing or too long.
  labelInvalid,

  /// Neither street, postal code nor city.
  placeMissing,

  /// Another field is too long.
  tooLong,

  /// The country is on no list.
  countryUnknown,

  /// The address is not (or no longer) one of the customer's.
  unknown,

  /// The address is archived: it is not made the default.
  archived,

  /// Someone changed the address since it was read.
  stale,

  /// The customer is not (or no longer) one of the business's.
  customerGone,

  /// The person may not manage the billing customers.
  notAllowed,

  /// Anything else, a lost connection first.
  failed,
}

/// The rules [d] passes before it is sent, by the field each problem shows under; empty when it does.
Map<String, CustomerAddressProblem> validateCustomerAddress(CustomerAddressDraft d) {
  bool longer(String text, int limit) => text.trim().length > limit;
  final noPlace = [d.street, d.postalCode, d.city].every((t) => t.trim().isEmpty);
  return {
    if (d.label.trim().isEmpty || longer(d.label, CustomerAddressLimits.label))
      CustomerAddressFields.label: CustomerAddressProblem.labelInvalid,
    if (noPlace) CustomerAddressFields.street: CustomerAddressProblem.placeMissing,
    for (final (field, text, limit) in [
      (CustomerAddressFields.recipient, d.recipient, CustomerAddressLimits.recipient),
      (CustomerAddressFields.street, d.street, CustomerAddressLimits.street),
      (CustomerAddressFields.postalCode, d.postalCode, CustomerAddressLimits.postalCode),
      (CustomerAddressFields.city, d.city, CustomerAddressLimits.city),
      (CustomerAddressFields.phone, d.phone, CustomerAddressLimits.phone),
      (CustomerAddressFields.note, d.note, CustomerAddressLimits.note),
    ])
      if (longer(text, limit)) field: CustomerAddressProblem.tooLong,
  };
}

/// The addresses a business keeps for its billing customers.
abstract class CustomerAddressRepository {
  /// Every address of the customer [subjectId], archived ones included and last, the default first.
  Future<List<CustomerAddress>> addresses(String workspaceId, String subjectId);

  /// Makes an address of [subjectId] ([existing] null), or edits [existing] at the revision it was read. Once per
  /// [requestId].
  Future<CustomerAddress> save(
    String workspaceId,
    String subjectId,
    CustomerAddressDraft draft, {
    CustomerAddress? existing,
    required String requestId,
  });

  /// Archives [address] ([archived] true) or takes it back, at the revision it was read. Once per [requestId].
  Future<void> setArchived(
    String workspaceId,
    CustomerAddress address, {
    required bool archived,
    required String requestId,
  });
}
