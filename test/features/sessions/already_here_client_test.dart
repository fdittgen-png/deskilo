// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Naming a new client at the desk shows who has that name already, and taking them books them, not a second record.
import 'dart:async';

import 'package:deskilo/core/people/same_person.dart';
import 'package:deskilo/core/people/same_person_port_provider.dart';
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:deskilo/features/sessions/presentation/session_client_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/already_here_port.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

const _camille =
    PersonHit(kind: PersonHitKind.client, id: 'camille', name: 'Camille Roux', reason: 'name', strength: PersonHitStrength.nameOnly);

void main() {
  late RecordedSamePerson port;
  late ClientPickerController picker;

  /// The picker of the desk's sheets, naming a new client.
  Future<void> open(WidgetTester tester) async {
    port = RecordedSamePerson();
    picker = ClientPickerController();
    addTearDown(picker.dispose);
    await pumpApp(
      tester,
      Scaffold(body: SingleChildScrollView(child: SessionClientPicker(workspaceId: 'ws-1', controller: picker))),
      size: const Size(390, 1600),
      overrides: [...standardTestOverrides(), samePersonPortProvider.overrideWithValue(port)],
    );
    await tester.pumpAndSettle();
    await pressKey(tester, 'client-new');
  }

  /// Types [text] in the field labelled [label] and leaves it.
  Future<void> name(WidgetTester tester, String label, String text) async {
    await tester.enterText(find.widgetWithText(TextField, label), text);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  }

  testWidgets('who has the name already is chosen, and no new client is named', (tester) async {
    await open(tester);
    port.hits = const [_camille];
    await name(tester, 'First name', 'Camille');
    await name(tester, 'Last name', 'Roux');
    expect(port.asked.last.toWire(), {'first_name': 'Camille', 'last_name': 'Roux', 'party': 'person'});
    expect(_key('already-here-other-camille'), findsNothing);
    await pressKey(tester, 'already-here-take-camille');
    expect(picker.adding, isFalse);
    expect(picker.chosen?.memberId, 'camille');
    expect(picker.choice, isNot(isA<NewClientName>()));
    expect(find.text('Client: Camille Roux'), findsOneWidget);
  });

  testWidgets('whoever goes on past the line names a new client', (tester) async {
    await open(tester);
    port.hits = const [_camille];
    await name(tester, 'First name', 'Camille');
    expect(_key('already-here-camille'), findsOneWidget);
    expect(picker.chosen, isNull);
    expect(picker.choice, isNotNull);
    expect(port.told, isEmpty);
  });

  testWidgets('a former member, a teacher and a company they may work for are only named', (tester) async {
    await open(tester);
    port.hits = const [
      PersonHit(kind: PersonHitKind.formerMember, id: 'old', name: 'Camille Roux', strength: PersonHitStrength.nameOnly),
      PersonHit(kind: PersonHitKind.teacher, id: 't-1', name: 'Camille Roux', strength: PersonHitStrength.nameOnly),
      PersonHit(kind: PersonHitKind.customer, id: 'c-9', name: 'Roux SARL', relation: PersonHitRelation.worksFor),
    ];
    await name(tester, 'First name', 'Camille');
    for (final id in ['old', 't-1', 'c-9']) {
      expect(_key('already-here-$id'), findsOneWidget);
      expect(_key('already-here-take-$id'), findsNothing);
      expect(_key('already-here-other-$id'), findsNothing);
    }
  });

  testWidgets('no hit and a failed question say nothing, the next field asks again, and a late answer is dropped', (tester) async {
    await open(tester);
    await name(tester, 'First name', 'Anna');
    expect(port.asked, hasLength(1));
    port
      ..fails = true
      ..hits = const [_camille];
    await name(tester, 'Last name', 'Berg');
    expect(tester.takeException(), isNull);
    expect(_key('already-here-camille'), findsNothing);
    port.fails = false;
    await name(tester, 'Last name', 'Berge');
    expect(_key('already-here-camille'), findsOneWidget);
    final late = port.holdNext = Completer<SamePersonAnswer>();
    await name(tester, 'Last name', 'Berger');
    port.hits = const [];
    await name(tester, 'Last name', 'Bergen');
    late.complete((hits: const [_camille], more: false));
    await tester.pumpAndSettle();
    expect(_key('already-here-camille'), findsNothing);
    expect(picker.choice, isNotNull);
  });
}
