// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What every form that names a business holds of it, whoever the business is to us: a customer, a supplier or one of
// our own sites. Plain values, so a register's answer and a form can hand them to each other.

/// A postal address as a form holds it: [country] and [subdivision] are codes, or empty.
typedef PostalAddress = ({String street, String postalCode, String city, String country, String subdivision});

/// The name, the VAT number and the address of a business.
class PartyValues {
  const PartyValues({this.name = '', this.vatId = '', this.address = noAddress});

  /// A business not entered yet, met in [country]: where the person's own business is, until they say otherwise.
  PartyValues.startingIn(String country)
    : name = '',
      vatId = '',
      address = (street: '', postalCode: '', city: '', country: country, subdivision: '');

  /// An address with nothing entered.
  static const PostalAddress noAddress = (street: '', postalCode: '', city: '', country: '', subdivision: '');

  final String name;

  /// The VAT number as typed, never normalised here.
  final String vatId;
  final PostalAddress address;
}
