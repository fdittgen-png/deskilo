// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The client as an invoice prints it: the name and the postal block, from the frozen buyer party (moved out of
// report_data.dart, #5220).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../profile/domain/personal_info.dart';

/// The name an invoice prints for a customer: the company, else the first name and the LAST NAME in capitals.
String nameOnInvoice({required String firstName, required String lastName, required String company}) =>
    PersonalInfo(firstName: firstName, lastName: lastName, company: company).fullName;

/// The client's postal block as the document prints it — one line per
/// element, the same renderer as the profile form and the SQL twin
/// (#886) — from the frozen buyer party (0069) or the flat snapshot on
/// legacy invoices.
String clientAddressOf(
    Invoice invoice, String workspaceCountry, ReportStrings strings) {
  final buyer = invoice.buyerParty;
  if (buyer == null) return invoice.memberAddress;
  final person = buyer.person.trim();
  return PersonalInfo(
    company: buyer.company,
    // #912 — the person inside the organisation, rebuilt into the two
    // halves the block renders from. Only the rendering cares which is
    // which, and the frozen party keeps the name whole.
    firstName: person,
    street: buyer.street,
    postalCode: buyer.postalCode,
    city: buyer.city,
    subdivision: buyer.subdivision,
    countryCode: buyer.country,
  ).postalBlock(
    workspaceCountry: workspaceCountry,
    // #910 — the name the document prints above this block. When the
    // client IS the company, the block drops it rather than saying it
    // twice; when a person is named, the company stays where it belongs.
    nameAbove: clientNameOf(invoice),
    // #912 — in the reader's language, from the code the party froze.
    courtesyWord: strings.courtesyWord(Courtesy.fromWire(buyer.courtesy)),
    // #3649 -- a client abroad is named in the reader's language.
    countryName: strings.countryName,
  );
}

/// The client's full name: the frozen buyer party, else the snapshot,
/// else the frozen company (#910).
String clientNameOf(Invoice invoice) => invoice.clientName;
