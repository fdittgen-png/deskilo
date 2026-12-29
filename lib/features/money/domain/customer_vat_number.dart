// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The VAT numbers a customer has beside the first one of its record, one for each other country, and which of all its numbers a
// quote or an order is sold with.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import 'vies_check.dart';

/// A VAT number of a customer with the country it is from.
typedef CustomerVatId = ({String vatId, String country});

/// One further VAT number of a customer with what the checking service said of it last.
class CustomerVatNumber {
  const CustomerVatNumber({required this.id, required this.vatId, required this.country, this.check = ViesCheck.none});

  /// Reads one row of `customer_vat_numbers_v1`.
  factory CustomerVatNumber.fromJson(JsonReader r) => CustomerVatNumber(
    id: r.stringOr('id'),
    vatId: r.stringOr('vat_id'),
    country: r.stringOr('country'),
    check: ViesCheck.fromRow(r.json),
  );

  final String id;
  final String vatId;

  /// The country the number names itself.
  final String country;
  final ViesCheck check;
}

/// The further VAT numbers of a customer as the server answers them to who asks.
class CustomerVatNumbers {
  const CustomerVatNumbers({required this.may, required this.firstCountry, required this.numbers});

  /// Reads the answer of `customer_vat_numbers_v1`.
  factory CustomerVatNumbers.of(Object? raw) {
    final r = JsonReader.of(raw, context: 'customer vat numbers');
    return CustomerVatNumbers(
      may: r.isTrue('may'),
      firstCountry: r.stringOr('first_country'),
      numbers: r.objects('numbers', CustomerVatNumber.fromJson),
    );
  }

  /// Whether who asks may add, change and remove them.
  final bool may;

  /// The country of the first number, '' for none: it takes no further one.
  final String firstCountry;
  final List<CustomerVatNumber> numbers;

  /// These numbers with each one written as [as] says; the ids, the countries and the checks stay.
  CustomerVatNumbers written(String Function(String vatId) as) => CustomerVatNumbers(
    may: may,
    firstCountry: firstCountry,
    numbers: [for (final n in numbers) CustomerVatNumber(id: n.id, vatId: as(n.vatId), country: n.country, check: n.check)],
  );

  /// The id of the further number that is [vatId]; null when it is the first one of the record or none of them.
  String? idOf(String vatId) =>
      numbers.where((n) => n.country != firstCountry && bareVatId(n.vatId) == bareVatId(vatId)).firstOrNull?.id;
}

/// Reads and writes the further VAT numbers of customers. Each answer holds them as they stand afterwards.
abstract interface class CustomerVatNumberRepository {
  /// The further numbers of the customer [subjectId].
  Future<CustomerVatNumbers> numbers(String workspaceId, String subjectId);

  /// Keeps [vatId] as the number of the country it names; one that stood there is replaced.
  Future<CustomerVatNumbers> save(String workspaceId, String subjectId, String vatId);

  /// Removes the further number [numberId]; an invoice that was issued keeps its own copy.
  Future<CustomerVatNumbers> remove(String workspaceId, String subjectId, String numberId);
}

/// The two letters VAT numbers of the country [code] begin with: its code, only Greece writes EL.
String vatIdPrefixOf(String code) => code == 'GR' ? 'EL' : code;

/// [vatId] in capitals without spaces and signs, to compare two of them. A Greek number that was written with the country's code
/// is the one that begins with EL, as the server reads it.
String bareVatId(String vatId) => vatId
    .toUpperCase()
    .replaceAll(RegExp('[^A-Z0-9]'), '')
    .replaceFirstMapped(RegExp('^[A-Z]{2}'), (prefix) => vatIdPrefixOf(prefix[0]!));

/// The two letters [vatId] begins with; '' for a number that names no country.
String vatIdPrefix(String vatId) => RegExp('^[A-Z]{2}').stringMatch(bareVatId(vatId)) ?? '';

/// The one of [numbers] that is [vatId]; null when the customer does not have it.
CustomerVatId? vatIdAmong(List<CustomerVatId> numbers, String? vatId) => vatId == null
    ? null
    : numbers.where((n) => bareVatId(n.vatId) == bareVatId(vatId)).firstOrNull;

/// The VAT number a document sells with: the one [chosen] while the customer still has it, else the one of the only other
/// country its goods go to, else the first of [numbers]; '' for a customer without one. The twin of the server's
/// document_vat_id: [to] says where the goods go, and [seller] is the country they are sold from.
String vatIdSoldWith(
  List<CustomerVatId> numbers, {
  required String? chosen,
  required String seller,
  required Iterable<String> to,
}) {
  final abroad = {...to}..removeAll({seller, ''});
  final there = abroad.length == 1 ? numbers.where((n) => n.country == abroad.single).firstOrNull : null;
  return (vatIdAmong(numbers, chosen) ?? there ?? numbers.firstOrNull)?.vatId ?? '';
}
