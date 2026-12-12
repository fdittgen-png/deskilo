// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4535 -- the legal forms of a country, asked of its installed invoice mentions add-on: the list a business picks its
// form from, and the register or law the list comes from. A country that lists none keeps the free text.
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';

import 'installed_invoice_mentions.dart';
import 'jurisdiction_resolver.dart';

/// The forms the installed add-on of [countryCode] lists, in the order they are offered; empty when it lists none.
List<LegalFormEntry> installedLegalForms(String countryCode) =>
    switch (resolveInvoiceMentions(LegalContext(countryCode: countryCode), installedInvoiceMentions)) {
      ResolvedMentions(:final contribution) => contribution.legalForms,
      _ => const <LegalFormEntry>[],
    };

/// #4833 -- the trade register line the installed add-on of [countryCode] gives as its example; empty when it gives
/// none.
String installedRegistrationExample(String countryCode) =>
    switch (resolveInvoiceMentions(LegalContext(countryCode: countryCode), installedInvoiceMentions)) {
      ResolvedMentions(:final contribution) => contribution.registrationExample,
      _ => '',
    };
