// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Studio Brighton's one former member who is still a customer: Callum Lindsay left the studio owing his last class, and
// has bought a mat from it since. The invoices of before and after his leaving stand on the one record he always had.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:meta/meta.dart' show visibleForTesting;

import '../data/demo_customers_domain.dart';
import '../data/demo_money.dart';
import '../data/fake_billing_customers.dart';
import '../demo_space_ids.dart';
import 'demo_studio_seed.dart' show demoStudioSpace;

/// Who left the studio and is still its customer: a customer of its history (demo_studio_history_seed.dart).
@visibleForTesting
const demoStudioFormerCustomerId = 'brighton-customer-lindsay';

/// The number of what he bought after he left, in the studio's series for what is neither a class nor a pass.
@visibleForTesting
const demoStudioFormerCustomerInvoiceNumber = 'SB-2026-0003';

/// What he bought, in the studio's language.
const _title = 'Yoga mat';

/// The one line of his invoice, with its price in pence.
const _bought = InvoiceLine(label: _title, amountCents: 3200);

/// Where he lives, as his billing record has it: in the country of the studio.
final _record = BillingPartyDraft(
  firstName: 'Callum',
  lastName: 'Lindsay',
  street: '7 Sydney Street',
  postalCode: 'BN1 4EN',
  city: 'Brighton',
  countryCode: demoStudioSpace().countryCode,
  email: 'callum.lindsay@example.test',
);

/// The studio's customers beside its members: the one who left. That he was a member, and until when, is said by the
/// studio's members and not kept here.
FakeBillingCustomerRepository seedStudioBillingCustomers() => FakeBillingCustomerRepository()
  ..seed(
    demoStudioSpaceId,
    BillingParty(
      subjectId: demoStudioFormerCustomerId,
      revision: 1,
      capacity: 'consumer',
      draft: _record,
      status: 'exited',
      formerMember: true,
    ),
  );

/// The invoice of [today] for what he bought, months after he left; it is still to be paid.
void seedStudioFormerCustomerInvoice(DemoMoney money, DateTime today) => money.invoices.add(
  Invoice(
    id: 'demo-studio-former-customer-invoice',
    workspaceId: demoStudioSpaceId,
    memberId: demoStudioFormerCustomerId,
    number: demoStudioFormerCustomerInvoiceNumber,
    issuedAt: DateTime(today.year, today.month, today.day),
    title: _title,
    lines: const [_bought],
    totalCents: _bought.amountCents,
    currency: 'GBP',
    memberName: '${_record.firstName} ${_record.lastName}',
    memberAddress: '${_record.street}, ${_record.postalCode} ${_record.city}',
    workspaceName: 'Studio Brighton',
    workspaceAddress: '12 Kensington Gardens, BN1 4AL Brighton',
    issuerName: 'Ada',
    signature: 'f' * 64,
    keepsOriginal: true,
  ),
);
