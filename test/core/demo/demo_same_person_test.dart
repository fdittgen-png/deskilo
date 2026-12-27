// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo finds its own people: the form of a new customer has somebody to show there too.
import 'package:deskilo/core/demo/data/demo_same_person.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/people/same_person.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier, SupplierRepository;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A business without suppliers.
class _NoSuppliers extends Fake implements SupplierRepository {
  @override
  Future<List<Supplier>> fetchSuppliers(String workspaceId) async => const [];
}

void main() {
  test('an e-mail address in other letters is probably the same, and a name alone a quiet line', () async {
    final customers = FakeBillingCustomerRepository()
      ..seed(
        'ws',
        const BillingParty(
          subjectId: 'c-1',
          draft: BillingPartyDraft(firstName: 'Sophie', lastName: 'Martin', email: 'sophie@example.org'),
          revision: 1,
        ),
      );
    final port = Provider<SamePersonPort>(
      (ref) => DemoSamePerson(ref, teachersOf: (_) async => [(id: 't-1', name: 'Sophie Martin', retired: false)]),
      name: 'port',
    );
    final scope = ProviderContainer(
      overrides: [
        billingCustomerRepositoryProvider.overrideWithValue(customers),
        supplierRepositoryProvider.overrideWithValue(_NoSuppliers()),
      ],
    );
    addTearDown(scope.dispose);
    final byMail = await scope.read(port).ask('ws', const PersonFacts(email: 'Sophie@Example.org'));
    expect(byMail.hits.map((h) => (h.id, h.strength)), [('c-1', PersonHitStrength.probably)]);
    final byName = await scope.read(port).ask('ws', const PersonFacts(firstName: 'Sophie', lastName: 'Martin'));
    expect(byName.hits.map((h) => (h.id, h.strength)).toSet(), {
      ('c-1', PersonHitStrength.nameOnly),
      ('t-1', PersonHitStrength.nameOnly),
    });
  });
}
