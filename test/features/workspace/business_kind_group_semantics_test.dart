// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is asked under the chosen kind of business stands apart from the choice of the kind for a screen reader: the
// group has its own name alone, and the type of a shop is a control of its own that can be pressed.
import 'package:deskilo/features/workspace/presentation/widgets/business_kind_group.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('the type of a shop is a control of its own inside the kinds', (tester) async {
    final handle = tester.ensureSemantics();
    final label = AppLocalizationsEn().settingLabelBusinessShopType;
    await pumpApp(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: BusinessKindGroup(
            codes: const ['studio', 'shop'],
            chosen: 'shop',
            onChosen: (_) {},
            underChosen: ShopTypeField(type: 'other', onChanged: (_) {}),
          ),
        ),
      ),
    );
    final holders = <SemanticsNode>[];
    void look(SemanticsNode node) {
      if (!node.isMergedIntoParent && node.label.contains(label)) holders.add(node);
      node.visitChildren((child) {
        look(child);
        return true;
      });
    }

    look(tester.getSemantics(find.byType(Scaffold)));
    expect(holders, hasLength(1));
    final data = holders.single.getSemanticsData();
    expect(data.role, isNot(SemanticsRole.radioGroup));
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });
}
