// SPDX-License-Identifier: AGPL-3.0-or-later
import '../vat_declaration.dart';
import '../vat_form_terms.dart';
import '../vat_forms.dart';

/// The UStVA. The sales without VAT, by the help of ELSTER (https://www.elster.de/eportal/helpGlobal?themaGlobal=help_ustva_2019 and the
/// same page for 2026, read 28 Dec 2026):
///   * 43 exports and other tax-free sales with a right to deduct, 41 goods to a business in another member state, 48 tax-free without
///     that right.
///   * 21 only services for which a customer in another member state owes the tax.
///   * 45 every other sale whose place is not in Germany. It names neither buildings nor customers outside the Union: they are read
///     from that definition.
///   * 60 sales at home for which the customer owes the tax. 87 sales at home at 0 % (section 12 (3) UStG), beside 81 and 86.
/// The labels are those of the form of 2026.
final deUstvaSpec = VatFormSpec(
  country: 'DE',
  name: 'UStVA',
  validFrom: DateTime(2024),
  untaxedKinds: const VatUntaxedKindNames(
    goodsOut: vatExportCategory,
    goodsUnion: vatUnionGoodsCategory,
    atHome: vatDomesticReverseCategory,
    zero: vatDomesticZeroCategory,
  ),
  boxes: [
    VatBoxSpec(
      'Kz 81',
      '',
      formBox: 'ustva/Kz 81',
      base: [vatSales()],
      tax: [vatSales()],
      baseKey: 'Kz81',
      baseRounding: vatWholeDown,
    ),
    VatBoxSpec(
      'Kz 86',
      '',
      formBox: 'ustva/Kz 86',
      base: [vatSales()],
      tax: [vatSales()],
      baseKey: 'Kz86',
      baseRounding: vatWholeDown,
    ),
    VatBoxSpec(
      'Kz 87',
      'Umsätze zum Steuersatz von 0 %',
      base: [
        vatSales(categories: {vatDomesticZeroCategory}),
      ],
      baseKey: 'Kz87',
      baseRounding: vatWholeDown,
    ),
    VatBoxSpec(
      'Kz 35/36',
      '',
      formBox: 'ustva/Kz 35/36',
      base: [vatSales()],
      tax: [vatSales()],
      baseKey: 'Kz35',
      taxKey: 'Kz36',
      baseRounding: vatWholeDown,
    ),
    VatBoxSpec(
      'Kz 41',
      'Innergemeinschaftliche Lieferungen an Abnehmer mit USt-IdNr.',
      base: [
        vatSales(categories: {vatUnionGoodsCategory}),
      ],
      baseKey: 'Kz41',
      baseRounding: vatWholeDown,
    ),
    VatBoxSpec(
      'Kz 21',
      'Nicht steuerbare sonstige Leistungen (Leistungsort nicht im Inland)',
      base: [
        vatSales(categories: {'AE'}),
      ],
      baseKey: 'Kz21',
      baseRounding: vatWholeDown,
    ),
    VatBoxSpec(
      'Kz 45',
      'Übrige nicht steuerbare Umsätze (Leistungsort nicht im Inland)',
      base: [
        vatSales(categories: {'G', 'O'}),
      ],
      baseKey: 'Kz45',
      baseRounding: vatWholeDown,
    ),
    VatBoxSpec(
      'Kz 60',
      'Steuerpflichtige Umsätze, für die der Leistungsempfänger die Steuer nach § 13b Abs. 5 UStG schuldet',
      base: [
        vatSales(categories: {vatDomesticReverseCategory}),
      ],
      baseKey: 'Kz60',
      baseRounding: vatWholeDown,
    ),
    VatBoxSpec(
      'Kz 43',
      'Weitere steuerfreie Umsätze mit Vorsteuerabzug',
      base: [
        vatSales(categories: {'Z'}),
      ],
      baseKey: 'Kz43',
      baseRounding: vatWholeDown,
    ),
    VatBoxSpec(
      'Kz 48',
      'Steuerfreie Umsätze ohne Vorsteuerabzug',
      base: [
        vatSales(categories: {'E'}),
      ],
      baseKey: 'Kz48',
      baseRounding: vatWholeDown,
    ),
    VatBoxSpec(
      'Kz 66',
      'Vorsteuerbeträge aus Rechnungen von anderen Unternehmern',
      tax: [vatInput()],
      taxKey: 'Kz66',
    ),
    const VatBoxSpec(
      'Kz 83',
      'Verbleibende Umsatzsteuer-Vorauszahlung / Überschuss',
      tax: [
        VatTerm.box('Kz 81', tax: true),
        VatTerm.box('Kz 86', tax: true),
        VatTerm.box('Kz 35/36', tax: true),
        VatTerm.box('Kz 66', tax: true, factor: -1),
      ],
      taxKey: 'Kz83',
      always: true,
    ),
  ],
);
