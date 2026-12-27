// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The details and numbers of one record in the Demo, as a joining reads and writes them: the billing details, else the profile
// the business keeps.
import 'demo_orders_domain.dart' show BillingPartyDraft;
import 'fake_billing_customers.dart';
import 'workspace_repository.dart';

/// What a joining compares of one record: its billing details [d]; the profile the business keeps for it, [kept], is read where
/// there are none, and for the numbers those lack.
Map<String, String> demoJoinFields(BillingPartyDraft? d, Map<String, String> kept) => d == null
    ? kept
    : {
        'first_name': d.firstName, 'last_name': d.lastName, 'company': d.company, 'street': d.street,
        'postal_code': d.postalCode, 'city': d.city, 'country_code': d.countryCode, 'email': d.email, 'phone': d.phone,
        'vat_id': d.vatId.isEmpty ? kept['vat_id'] ?? '' : d.vatId,
        'legal_id': d.legalId.isEmpty ? kept['legal_id'] ?? '' : d.legalId,
      };

/// Writes the [numbers] a joining brings or takes back into the billing details of the record [id], else into the profile the
/// business keeps for it.
void demoEnterNumbers(
  FakeWorkspaceRepository workspaces,
  FakeBillingCustomerRepository customers,
  String workspaceId,
  String id,
  Map<String, String> numbers,
) {
  final (vatId, legalId) = (numbers['vat_id'], numbers['legal_id']);
  if (customers.enterNumbers(workspaceId, id, vatId: vatId, legalId: legalId)) return;
  workspaces.enterKeptNumbers(id, vatId: vatId, legalId: legalId);
}
