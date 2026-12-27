// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of a new supplier shows who is here already: a supplier is chosen, and a person who is here in another role gets
// the form for themselves.
import 'dart:async';

import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/people/same_person.dart';
import 'package:deskilo/core/people/same_person_port_provider.dart';
import 'package:deskilo/features/money/presentation/widgets/new_supplier.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/already_here_port.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_workspace_context.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

const _supplier = PersonHit(kind: PersonHitKind.supplier, id: 's-1', name: 'Papeterie Nord', reason: 'vat_id');
const _customer = PersonHit(kind: PersonHitKind.customer, id: 'c-1', name: 'Sophie Martin', reason: 'email');

void main() {
  late FakeSupplierRepository suppliers;
  late RecordedSamePerson port;
  String? chosen;

  /// Opens the form from a field that picks a supplier, in a business that has one.
  Future<void> open(WidgetTester tester) async {
    suppliers = FakeSupplierRepository()..suppliers.add(const Supplier(id: 's-1', number: '1', name: 'Papeterie Nord'));
    port = RecordedSamePerson();
    chosen = null;
    await pumpApp(
      tester,
      Scaffold(
        body: WithNewSupplier(
          workspaceId: 'ws-1',
          onMade: (id) => chosen = id,
          // the field itself shows the suppliers, so their list is alive while the form is open
          builder: (add) => Consumer(
            builder: (_, ref, _) {
              ref.watch(suppliersProvider('ws-1'));
              return TextButton(onPressed: add, child: const Text('add'));
            },
          ),
        ),
      ),
      size: const Size(390, 3000),
      overrides: [
        ...standardTestOverrides(),
        testReadyWorkspaceContext(),
        myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases}),
        supplierRepositoryProvider.overrideWithValue(suppliers),
        samePersonPortProvider.overrideWithValue(port),
      ],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
  }

  testWidgets('a supplier who is here is chosen, and no second one is made', (tester) async {
    await open(tester);
    port.hits = const [_supplier];
    await leaveField(tester, 'supplier-tax-id', 'FR40303265045');
    expect(port.asked.single.vatId, 'FR40303265045');
    await pressKey(tester, 'already-here-take-s-1');
    expect(_key('supplier-save'), findsNothing);
    expect(chosen, 's-1');
    expect(suppliers.suppliers, hasLength(1));
  });

  testWidgets('a customer who is here gets the form for themselves, with what was typed, and is linked', (tester) async {
    await open(tester);
    port.hits = const [_customer];
    await leaveField(tester, 'supplier-name', 'Sophie Martin');
    await leaveField(tester, 'supplier-contact', 'sophie@example.org');
    expect(port.asked.last.email, 'sophie@example.org');
    await pressKey(tester, 'already-here-take-c-1');
    // the form is open again, for her: that she is here is known and not said
    expect(find.text('sophie@example.org'), findsOneWidget);
    await leaveField(tester, 'supplier-city', 'Lille');
    await leaveField(tester, 'supplier-postal', '59000');
    expect(_key('already-here-c-1'), findsNothing);
    await pressKey(tester, 'supplier-save');
    expect(suppliers.suppliers, hasLength(2));
    expect(suppliers.partyMembers, {chosen: 'c-1'});
    expect(port.told, isEmpty);
  });

  testWidgets('who supplies already in another record is not offered this form again', (tester) async {
    await open(tester);
    port.hits = const [
      PersonHit(kind: PersonHitKind.customer, id: 'c-1', name: 'Sophie Martin', reason: 'email', roles: {'supplier'}),
      PersonHit(kind: PersonHitKind.teacher, id: 't-1', name: 'Sophie Martin', reason: 'name', strength: PersonHitStrength.nameOnly),
    ];
    await leaveField(tester, 'supplier-name', 'Sophie Martin');
    expect(_key('already-here-c-1'), findsOneWidget);
    expect(_key('already-here-take-c-1'), findsNothing);
    expect(_key('already-here-t-1'), findsOneWidget);
    expect(_key('already-here-take-t-1'), findsNothing);
  });

  testWidgets('"It is somebody else" is written for the new supplier, again with the same request id', (tester) async {
    await open(tester);
    port
      ..hits = const [_customer]
      ..tellFailures = 1;
    await leaveField(tester, 'supplier-name', 'Sophie Martin');
    await pressKey(tester, 'already-here-other-c-1');
    expect(_key('already-here-c-1'), findsNothing);
    await pressKey(tester, 'supplier-save');
    expect(chosen, isNot('s-1'));
    expect(port.told, hasLength(2));
    expect(port.told.map((t) => t.requestId).toSet(), hasLength(1));
    expect(port.told.last, (kind: PersonHitKind.supplier, id: chosen, others: port.told.last.others, requestId: port.told.last.requestId));
    expect(port.told.last.others, ['c-1']);
    expect(suppliers.partyMembers, isEmpty);
  });

  testWidgets('no hit, a failed question and a late answer say nothing, and saving goes on', (tester) async {
    await open(tester);
    await leaveField(tester, 'supplier-name', 'Atelier');
    expect(port.asked, hasLength(1));
    port
      ..fails = true
      ..hits = const [_customer];
    await leaveField(tester, 'supplier-name', 'Atelier Sud');
    expect(tester.takeException(), isNull);
    port.fails = false;
    final late = port.holdNext = Completer<SamePersonAnswer>();
    await leaveField(tester, 'supplier-name', 'Atelier Est');
    port.hits = const [];
    await leaveField(tester, 'supplier-name', 'Atelier Ouest');
    late.complete((hits: const [_customer], more: false));
    await tester.pumpAndSettle();
    expect(_key('already-here-c-1'), findsNothing);
    await pressKey(tester, 'supplier-save');
    expect(suppliers.suppliers.last.name, 'Atelier Ouest');
  });

  testWidgets('a person who may work for the supplier is said, and cannot be taken', (tester) async {
    await open(tester);
    port.hits = const [
      PersonHit(kind: PersonHitKind.customer, id: 'c-1', name: 'Sophie Martin', reason: 'email', relation: PersonHitRelation.contactOf),
    ];
    await leaveField(tester, 'supplier-name', 'Martin SARL');
    expect(_key('already-here-c-1'), findsOneWidget);
    expect(_key('already-here-take-c-1'), findsNothing);
    expect(_key('already-here-other-c-1'), findsNothing);
  });
}
