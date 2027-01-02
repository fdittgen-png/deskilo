// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tab goes through a form from top to bottom, whether a field stands alone or beside another one. Two fields of a pair
// are built later than the field of full width under them (the pair measures its room first), and that must not make
// the keyboard jump over the single ones.
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/core/ui/kit/field_pair.dart';
import 'package:deskilo/core/ui/kit/form_scroll.dart';
import 'package:deskilo/core/ui/kit/sectioned_page.dart';
import 'package:deskilo/features/workspace/domain/payment_instructions.dart';
import 'package:deskilo/features/workspace/presentation/widgets/payment_instructions_fields.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// [page] in a window [width] wide, walked as a page of the desk is.
Future<void> _pump(WidgetTester tester, double width, Widget page) async {
  tester.view.physicalSize = Size(width, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: FocusTraversalGroup(policy: PageTraversalPolicy(), child: page),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The labels of the fields Tab reaches, one press after the other, [presses] times.
Future<List<String?>> _walk(WidgetTester tester, int presses) async {
  final walked = <String?>[];
  for (var i = 0; i < presses; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final at = FocusManager.instance.primaryFocus?.context;
    walked.add(at?.findAncestorWidgetOfExactType<AppTextField>()?.label);
  }
  return walked;
}

void main() {
  for (final width in const <double>[1440, 820, 390]) {
    testWidgets('single and paired fields are walked from top to bottom at $width px', (tester) async {
      Widget field(String name) => AppTextField(label: name, controller: TextEditingController());
      await _pump(
        tester,
        width,
        FormScroll(
          children: [
            field('1'),
            FieldPair(first: field('2'), second: field('3')),
            field('4'),
            FieldPair(first: field('5'), second: field('6')),
            field('7'),
          ],
        ),
      );
      expect(await _walk(tester, 7), ['1', '2', '3', '4', '5', '6', '7']);
    });

    testWidgets('the payment instructions are walked from the IBAN to the reference at $width px', (tester) async {
      final draft = PaymentInstructionsDraft(const PaymentInstructions());
      addTearDown(draft.dispose);
      final groups = PaymentInstructionsGroups(draft: draft, countryCode: 'FR', enabled: true);
      await _pump(
        tester,
        width,
        Builder(
          builder: (context) => SectionedPage(
            id: 'payment',
            sections: [
              PageSection(id: 'bank', title: 'Bank', padded: true, children: groups.bank(context)),
              PageSection(id: 'wallets', title: 'Wallets', padded: true, children: groups.wallets(context)),
              PageSection(id: 'reference', title: 'Reference', padded: true, children: groups.reference(context)),
            ],
          ),
        ),
      );
      final fields = tester.widgetList<AppTextField>(find.byType(AppTextField, skipOffstage: false));
      final labels = [for (final field in fields) field.label];
      expect(labels, hasLength(8));
      expect(await _walk(tester, 8), labels);
    });
  }
}
