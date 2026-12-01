// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4566 -- the language a Demo invoice is written in, frozen when it is
// issued, as the server's insert trigger freezes it (0753,
// invoice_legal_language_freeze -> invoice_document_language): a language the
// seller's subdivision requires, else the customer's where the country allows
// it, else the business's document language; the format locale is that
// language paired with the seller's country (`fr_CH`). A document then keeps
// its language whatever the business later changes.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../../../locale/report_language.dart';
import '../workspace_repository.dart';

/// The language and format locale of a document [workspaceId] issues to
/// [memberId] on [day], read from [business] as it stands then; null when the
/// business is not one this Demo store holds.
({String language, String formatLocale})? demoFrozenDocumentLocale(
  FakeWorkspaceRepository business,
  TaxReferenceSet reference, {
  required String workspaceId,
  required String memberId,
  required DateTime day,
}) {
  final workspace = business.workspaces
      .where((w) => w.id == workspaceId)
      .firstOrNull;
  if (workspace == null) return null;
  final country = workspace.countryCode.trim().toUpperCase();
  final facts = reference.documentLanguagesOf(country, asOf: isoDay(day));
  final subdivision = '${workspace.invoiceLegal['subdivision'] ?? ''}'
      .trim()
      .replaceFirst(RegExp('^[A-Za-z]{2}-'), '')
      .toUpperCase();
  final required = facts?.requiredBySubdivision[subdivision];
  final customer = (facts?.customerLanguage ?? false)
      ? [business.myMember, ...business.otherMembers]
            .where((m) => m.id == memberId && m.workspaceId == workspaceId)
            .firstOrNull
            ?.preferredLocaleOverride
      : null;
  final language = documentLanguagesShipped.contains(required)
      ? required!
      : documentLanguagesShipped.contains(customer)
      ? customer!
      : businessDocumentLanguage(
          workspaceLocale: workspace.defaultLocale,
          countryLanguages: facts?.languages ?? const [],
        );
  return (language: language, formatLocale: '${language}_$country');
}
