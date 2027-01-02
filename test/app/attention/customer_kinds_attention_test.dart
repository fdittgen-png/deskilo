// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A French business is asked for the customers of whom nobody has said whether they are consumers or professionals.
import 'package:deskilo/app/attention_sources/customer_kind_attention_source.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

/// Five customers: two nobody spoke of, one of each kind, and an archived one who is billed no more.
const _customers = [
  BillingParty(subjectId: 'c1', revision: 1, draft: BillingPartyDraft(lastName: 'Morel')),
  BillingParty(subjectId: 'c2', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi')),
  BillingParty(subjectId: 'c3', revision: 1, draft: BillingPartyDraft(lastName: 'Petit'), capacity: 'consumer'),
  BillingParty(subjectId: 'c4', revision: 1, draft: BillingPartyDraft(company: 'Papeterie Nord'), capacity: 'business'),
  BillingParty(subjectId: 'c5', revision: 1, draft: BillingPartyDraft(lastName: 'Roux'), archived: true),
];

/// The lines of the source for a business in [country] whose legal identity states [legal].
Future<List<Attention>> _lines(String country, {Map<String, dynamic> legal = const {}}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.workspaces[0] = workspace.workspaces.first.copyWith(countryCode: country, invoiceLegal: legal);
  final lines = FutureProvider((ref) => customerKindsAttention.lines(ref));
  final container = ProviderContainer(
    overrides: [
      ...standardTestOverrides(workspace: workspace),
      billingCustomersProvider.overrideWith((ref, id) async => _customers),
    ],
  );
  addTearDown(container.dispose);
  final held = container.listen(lines, (_, _) {});
  addTearDown(held.close);
  return container.read(lines.future);
}

void main() {
  test('a French business is asked for its two customers without a kind, and led to the customers', () async {
    final line = (await _lines('FR')).single;
    expect((line.action, line.count, line.route), (AttentionAction.sayCustomerKinds, 2, '/money/customers'));
  });

  test('one kind stated for all in the legal identity answers it', () async {
    expect(await _lines('FR', legal: {'customer_capacity': 'consumer'}), isEmpty);
  });

  test('a business in another country is not asked', () async {
    expect(await _lines('DE'), isEmpty);
  });
}
