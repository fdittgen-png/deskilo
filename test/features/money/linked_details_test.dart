// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A record beside the details of its linked business: what counts as a difference, what taking them over changes, and
// when a supplier is not saved.
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/supplier_commands.dart';
import 'package:deskilo/features/money/domain/business_link.dart';
import 'package:deskilo/features/money/domain/linked_details.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter_test/flutter_test.dart';

const _card = BusinessCard(
  legalName: 'Atelier  Plume', street: '', postalCode: '34000', city: 'Montpellier', countryCode: 'fr',
  vatId: 'FR 11.222', legalId: '123 456', currency: 'EUR', chargesVat: true,
);

/// Keeps what is saved.
class _Repository extends Fake implements SupplierRepository {
  final List<SupplierDraft> saved = [];

  @override
  Future<String> save(String workspaceId, SupplierDraft draft) async {
    saved.add(draft);
    return draft.id!;
  }
}

void main() {
  test('spaces, signs and capitals are no difference, nor is what the business left empty', () {
    const mine = Supplier(
      id: 's', number: '1', name: 'Atelier Plume', street: '1 rue Vieille', postalCode: '34000', city: 'Lyon',
      countryCode: 'FR', taxIdEntered: 'fr11222',
    );
    expect(differencesOf(supplierDetails(mine), _card), [(detail: LinkedDetail.city, mine: 'Lyon', theirs: 'Montpellier')]);
  });

  test('the number of a VAT group gives way to the business\'s own', () {
    const mine = Supplier(id: 's', number: '1', name: 'Atelier Plume', taxIdEntered: 'FR9', taxIdKind: SupplierIdKind.vatGroup);
    final draft = supplierWithTheirs(mine, differencesOf(supplierDetails(mine), _card));
    expect((draft.taxId, draft.taxIdKind), ('FR 11.222', SupplierIdKind.vat));
  });

  test('a tax number another supplier has is refused before anything is saved', () async {
    const mine = Supplier(id: 's', number: '1', name: 'Atelier Plume');
    const other = Supplier(id: 'o', number: '2', name: 'Plume', taxIdEntered: 'FR11222');
    final repository = _Repository();
    final taken = differencesOf(supplierDetails(mine), _card);
    final commands = SupplierCommands(repository);
    final refused = await commands.takeTheirs('ws', mine, taken, readAgain: () async => const [mine, other]);
    expect(
      refused,
      isA<CommandRefused<void>>().having(
        (r) => (r.refusal.cause as TakeDetailsRefusal?)?.kind, 'kind', TakeDetailsRefusalKind.taxIdTaken),
    );
    expect(repository.saved, isEmpty);
    expect(await commands.takeTheirs('ws', mine, taken, readAgain: () async => const [mine]), isA<CommandDone<void>>());
    expect(repository.saved.single.city, 'Montpellier');
  });
}
