// SPDX-License-Identifier: AGPL-3.0-or-later
import 'national_invoice_rules.dart';
import 'vatex_codes.dart';

/// How the workspace stands towards VAT — the one fact EN 16931 cannot
/// guess and cannot omit (BT-151, the invoice's tax category).
///
/// The norm's fatal rules differ per category, which is why this is a
/// declaration and not a default:
///  * [notSubject] → category `O`. BR-O-02 FORBIDS a seller VAT or tax
///    registration identifier; BR-CO-26 still needs an identifier, so the
///    legal registration number (BT-30) carries it.
///  * [exempt] → category `E`. BR-E-02 REQUIRES a seller VAT identifier
///    (BT-31), a tax registration identifier (BT-32) or the VAT number of a
///    tax representative (BT-63), and BR-E-10 an exemption reason. A small
///    business that was given no VAT number states its registration number as
///    BT-32.
///  * [vatRegistered] → category `S`. BR-S-02 REQUIRES a seller VAT
///    identifier and BR-S-05 the rate on every position, which is what the
///    workspace's VAT rates (0072) supply. An invoice issued before any
///    rate existed carries none, and the export still refuses it rather
///    than declare a zero tax the seller does owe.
enum VatRegime {
  /// Services outside the scope of VAT.
  notSubject,

  /// Within scope but exempt — a national small-business scheme
  /// (franchise en base de TVA, Kleinunternehmerregelung, régimen de
  /// franquicia…).
  exempt,

  /// A VAT-charging business.
  vatRegistered,
}

const _wire = {
  VatRegime.notSubject: 'not_subject',
  VatRegime.exempt: 'exempt',
  VatRegime.vatRegistered: 'vat_registered',
};

String vatRegimeWire(VatRegime regime) => _wire[regime]!;

VatRegime vatRegimeFromWire(String? wire) => switch (wire) {
      'exempt' => VatRegime.exempt,
      'vat_registered' => VatRegime.vatRegistered,
      _ => VatRegime.notSubject,
    };

extension VatRegimeRules on VatRegime {
  /// The UNCL5305 tax category code the positions carry (BT-151).
  String get taxCategoryCode => switch (this) {
        VatRegime.notSubject => 'O',
        VatRegime.exempt => 'E',
        // Never reaches the XML — the export refuses first.
        VatRegime.vatRegistered => 'S',
      };

  /// The VATEX exemption-reason code, where the code lists have one.
  /// Category O has exactly one (`VATEX-EU-O`, mandated by BR-O-10);
  /// category E has national codes — France's franchise en base is the
  /// only one this app can name with certainty, everything else falls
  /// back to the owner's free-text reason (BR-E-10 accepts either).
  String exemptionReasonCode(
    String countryCode, {
    required NationalInvoiceRules rules,
  }) => switch (this) {
        VatRegime.notSubject => vatexOutsideScope,
        VatRegime.exempt => rules.exemptionReasonCodeOf(countryCode),
        VatRegime.vatRegistered => '',
      };

  /// Whether the seller must state its own VAT number: it charges VAT, so it
  /// was given one (category S, BR-S-02).
  bool get requiresVatId => this == VatRegime.vatRegistered;

  /// Whether the registration number may stand in for a VAT number the seller
  /// was never given (category E, BR-E-02 accepts BT-32 in place of BT-31).
  bool get acceptsTaxRegistration => this == VatRegime.exempt;

  /// Category O must not carry one.
  bool get forbidsVatId => this == VatRegime.notSubject;
}
