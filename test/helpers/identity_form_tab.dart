// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The order Tab walks the identity form in, for the tests of the pages that show it.
import 'package:deskilo/app/desk_members/first_plan_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The fields of the identity form in the order they are asked, from the one after the first name.
const identityTabOrder = [
  'last-name', 'company', 'street', 'postal-code', 'city', 'country', //
  'phone-country', 'phone-number', 'email', 'vat-id', 'legal-id',
];

/// The part of the form that holds the focus: a field by its name, the plan, Save; null elsewhere.
String? _focused() {
  String? name;
  primaryFocus?.context?.visitAncestorElements((element) {
    final key = element.widget.key;
    if (element.widget is FirstPlanField) name = 'plan';
    if (key is ValueKey<String> && key.value.startsWith('personal-info-')) {
      name = key.value.substring('personal-info-'.length);
    }
    return name == null;
  });
  return name;
}

/// Presses Tab from the first name until Save has the focus, and answers with what had it on the way.
Future<List<String>> tabThroughIdentity(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('personal-info-first-name')));
  await tester.pump();
  final walked = <String>[];
  for (var i = 0; i < 30 && !walked.contains('save'); i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final name = _focused();
    if (name != null && !walked.contains(name)) walked.add(name);
  }
  return walked;
}
