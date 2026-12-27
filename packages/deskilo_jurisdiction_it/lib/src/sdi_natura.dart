// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3337 -- SdI's Natura codes: one fixed table of the Italian standard, read
// by the FatturaPA profile, the registro IVA and the stamp duty so the three
// give the same answer. It is Italian-only, so it lives in the Italian add-on;
// the application's registro IVA and stamp duty import it from here, a
// host-to-add-on dependency the removal check reports.
//
// Source: Agenzia delle Entrate, "Guida alla compilazione delle fatture elettroniche e dell'esterometro", version 1.9.
// | what                                               | Natura | note    | where in the guide                         |
// |----------------------------------------------------|--------|---------|--------------------------------------------|
// | not taxable in Italy for its place (art. 7-7-septies) | N2.1 |         | N2.1, whatever the country of the customer |
// | the same, the customer owes the VAT in the Union   | N2.1   | INVCONT | N2.1, for art. 21, comma 6-bis, letter a   |
// | a reverse charge at home                           | N6.9   |         | N6.9, never for a customer in the Union    |
// | a service for a business outside the Union         | N2.1   |         | N2.1, for art. 21, comma 6-bis, letter b   |
// | goods exported from the Union                      | N3.1   |         | N3.1, "esportazioni di beni" (art. 8)      |
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart' show SupplyNature;

/// The Natura of a supply that is not taxable in Italy because of its place.
const _elsewhere = 'N2.1';

/// TipoDato of the note that the customer owes the VAT in another member state.
const sdiReverseChargeNote = 'INVCONT';

/// Why a 0 % line carries no VAT, in SdI's codes (the FatturaPA and the
/// registro IVA read the same one). Null for a taxed line. Work on a building abroad is not taxable in Italy, so neither
/// its category nor the customer's country decides; a supply outside the Union is an export only where it is goods.
String? fatturaPaNatura(String category, {required String buyerCountry, SupplyNature nature = SupplyNature.service}) =>
    nature == SupplyNature.workAbroad
    ? _elsewhere
    : switch (category) {
        'O' => 'N2.2',
        'E' => 'N4',
        'Z' => 'N3.5',
        'K' => 'N3.2',
        'G' => nature == SupplyNature.goods ? 'N3.1' : _elsewhere,
        'AE' => buyerCountry.toUpperCase() == 'IT' ? 'N6.9' : 'N2.1',
        _ => null,
      };

/// Whether a line of [category] with [natura] carries the note [sdiReverseChargeNote]: the customer owes the VAT in
/// [taxedIn], which [isMemberState] knows as another state of the Union.
bool sdiReverseChargeAbroad(
  String category,
  String? natura, {
  required String taxedIn,
  required bool Function(String country) isMemberState,
}) => category == 'AE' && natura == _elsewhere && taxedIn.toUpperCase() != 'IT' && isMemberState(taxedIn);

/// One VAT total before it is stated: the rate, the category and nature it was frozen with, and its amounts.
typedef SdiVatPart = ({double percent, String category, SupplyNature nature, int net, int vat});

/// One VAT total as SdI wants it: the rate, its Natura (null on a taxed one, or where the table has none) and the amounts.
typedef SdiVatTotal = ({double percent, String? natura, int net, int vat});

/// [parts] with one total per rate and Natura, in the order in which each first appears: SdI compares a total with the sum
/// of the lines of that rate and Natura, so two totals of one Natura would both be wrong.
List<SdiVatTotal> sdiVatTotals(Iterable<SdiVatPart> parts, {required String buyerCountry}) {
  final sums = <(double, String?), SdiVatTotal>{};
  for (final part in parts) {
    final natura = part.percent == 0
        ? fatturaPaNatura(part.category, buyerCountry: buyerCountry, nature: part.nature)
        : null;
    final before = sums[(part.percent, natura)];
    sums[(part.percent, natura)] = (
      percent: part.percent,
      natura: natura,
      net: (before?.net ?? 0) + part.net,
      vat: (before?.vat ?? 0) + part.vat,
    );
  }
  return sums.values.toList();
}
