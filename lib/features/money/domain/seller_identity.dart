// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3429 (of #3328) -- how a seller's registration numbers print on an invoice,
// asked of the installed invoice mentions add-on of the seller's country (a
// Swiss UID, a Canadian business number and its Quebec number). A country with
// no add-on, or whose add-on does not know the number, prints it as written.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show easSchemeOf;

import '../../../core/jurisdiction/installed_invoice_mentions.dart';
import '../../../core/jurisdiction/jurisdiction_resolver.dart';

/// The seller's [vatId] and [legalId] as [country] prints them.
({String vatId, String legalId}) sellerIdentityOf(
  String country, {
  required String vatId,
  required String legalId,
}) {
  final resolution = resolveInvoiceMentions(
    LegalContext(countryCode: country),
    installedInvoiceMentions,
  );
  return switch (resolution) {
    ResolvedMentions(:final contribution) => (
      vatId: contribution.formatSellerVatId(vatId),
      legalId: contribution.formatSellerLegalId(legalId),
    ),
    NoMentions() => (vatId: vatId, legalId: legalId),
    RefusedMentions(:final kind) => throw StateError(
      'invoice mentions of $country: ${kind.name}',
    ),
  };
}

/// The seller's registration line: the text the business [stated], else its
/// registration number [legalId] under the name its [country] gives it
/// (`SIREN 123 456 789`). A number the country has no name for prints as it
/// was written.
String sellerRegistrationOf(
  String country, {
  required String stated,
  required String legalId,
}) {
  if (stated.trim().isNotEmpty) return stated;
  final number = legalId.trim();
  if (number.isEmpty) return '';
  final resolution = resolveInvoiceMentions(
    LegalContext(countryCode: country),
    installedInvoiceMentions,
  );
  if (resolution is! ResolvedMentions) return number;
  // A number the add-on writes its own way is a second tax number (Quebec's),
  // which its own mentions state: it is no register entry.
  if (resolution.contribution.formatSellerLegalId(number) != number) return '';
  final scheme = easSchemeOf(resolution.contribution.legalIdScheme(number));
  if (scheme == null) return number;
  // the code list names a national scheme with its country behind it: 'SIREN (FR)'
  final name = scheme.name.replaceFirst(RegExp(r'\s*\([A-Z]{2}\)$'), '');
  return '$name ${_grouped(number)}';
}

/// The digits of [number] as registers print them: three groups of three,
/// then the establishment's own digits, if any.
String _grouped(String number) {
  final digits = number.replaceAll(' ', '');
  final groups = RegExp(r'^(\d{3})(\d{3})(\d{3})(\d*)$').firstMatch(digits);
  if (groups == null) return number;
  return [for (var i = 1; i <= 4; i++) groups[i]!].where((g) => g.isNotEmpty).join(' ');
}

/// The name [country] gives a business's registration number (`SIREN`), empty where the app knows none.
String sellerRegistrationNameOf(String country) {
  final resolution = resolveInvoiceMentions(LegalContext(countryCode: country), installedInvoiceMentions);
  if (resolution is! ResolvedMentions) return '';
  // The scheme is told from the number's length; nine digits are the business itself, more are one of its places.
  final scheme = easSchemeOf(resolution.contribution.legalIdScheme('0' * 9));
  return scheme == null ? '' : scheme.name.replaceFirst(RegExp(r'\s*\([A-Z]{2}\)$'), '');
}
