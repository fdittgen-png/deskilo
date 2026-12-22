// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4536 -- the values of the rows an address is written from: the countries it may name, and the subdivisions of a
// country's addresses.
part of 'tax_value.dart';

/// #4536 -- `postal_country` (key `name`): the country's name in each language the app speaks, by language code.
class PostalCountryValue extends TaxValue {
  const PostalCountryValue({required this.names});
  PostalCountryValue.read(JsonReader r)
    : this(
        names: {
          for (final e in r.objectOrEmpty('names').entries)
            if (e.value case final String n) e.key: n,
        },
      );
  final Map<String, String> names;
  @override
  TaxDomain get domain => TaxDomain.postalCountry;
  @override
  Map<String, Object?> toJson() => {'names': names};
}

/// #4536 -- `subdivision` (key: the ISO 3166-2 code after the country): the name the country's post prints.
class SubdivisionValue extends TaxValue {
  const SubdivisionValue({required this.name});
  final String name;
  @override
  TaxDomain get domain => TaxDomain.subdivision;
  @override
  Map<String, Object?> toJson() => {'name': name};
}

/// #4536 -- the values of the rows a document or an address is written from (`document_language`, `document_paper`,
/// `postal_country`, `subdivision`), and the withdrawal period of a sale.
TaxValue _documentOrAddressValue(TaxDomain domain, JsonReader r) => switch (domain) {
  TaxDomain.documentLanguage => DocumentLanguageValue.read(r),
  TaxDomain.documentPaper => DocumentPaperValue.read(r),
  TaxDomain.postalCountry => PostalCountryValue.read(r),
  TaxDomain.subdivision => SubdivisionValue(name: r.string('name')),
  TaxDomain.withdrawalPeriod => WithdrawalPeriodValue.read(r),
  _ => throw ArgumentError.value(domain, 'domain', 'not a document, address or withdrawal domain'),
};
