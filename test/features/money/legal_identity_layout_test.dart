// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The legal identity page carries one control of another record: the
// envelope window, which lives in the invoice layout. The invariant: the
// page writes the layout only when it read it and the person chose another
// window; a layout whose read failed or has not arrived is never written,
// "follow the country" is a choice that is kept, and the control shows what
// is stored once the read answers.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/money/domain/address_window.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

const _designed = InvoicePdfTemplate(
  header: 'Atelier du Marché',
  addressWindow: AddressWindow.right,
);

const _field = ValueKey('legal-identity-address-window-field');
const _choice = ValueKey('invoice-address-window');
const _save = ValueKey('legal-identity-save');

/// The layout's port over the money store, recording every write; [read]
/// replaces the read when a test makes it fail or answer late.
class _Templates extends DemoReportTemplates {
  _Templates(this._money) : super(_money);

  final _Money _money;

  @override
  Future<InvoicePdfTemplate> fetchInvoicePdfTemplate(String workspaceId) {
    _money.reads++;
    final read = _money.read;
    return read == null ? super.fetchInvoicePdfTemplate(workspaceId) : read();
  }

  @override
  Future<void> setInvoicePdfTemplate(
    String workspaceId,
    InvoicePdfTemplate template,
  ) {
    _money.layoutWrites.add(template);
    return super.setInvoicePdfTemplate(workspaceId, template);
  }
}

class _Money extends DemoMoney {
  _Money({this.read}) {
    pdfTemplate = _designed;
  }

  Future<InvoicePdfTemplate> Function()? read;
  int reads = 0;
  final layoutWrites = <InvoicePdfTemplate>[];

  late final _templates = _Templates(this);

  @override
  DemoReportTemplates get reportTemplates => _templates;
}

/// A few frames, for a page that shows a progress while a read is held.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<FakeWorkspaceRepository> _open(WidgetTester tester, _Money money) async {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  await tester.binding.setSurfaceSize(const Size(800, 3200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(workspace: workspace, money: money),
      child: const DeskiloApp(),
    ),
  );
  await _frames(tester);
  await _push(tester);
  return workspace;
}

Future<void> _push(WidgetTester tester) async {
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(GoRouter.of(context).push('/legal-identity'));
  await _frames(tester);
}

/// The window the control shows: '' follows the country.
String? _shown(WidgetTester tester) =>
    tester.widget<AppDropdownField<String>>(find.byKey(_choice)).value;

/// Taps [target] and waits until the page has answered.
Future<void> _press(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  // A press that lands beside its control would prove nothing here.
  setUp(() => WidgetController.hitTestWarningShouldBeFatal = true);
  tearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);

  testWidgets('a layout whose read failed is not written by Save: the '
      'identity is saved, the design stays, and the window says it could '
      'not be read', (tester) async {
    final money = _Money(read: () async => throw StateError('no answer'));
    final workspace = await _open(tester, money);

    await tester.enterText(
      find.byKey(const ValueKey('legal-identity-legal-id')),
      '812345678',
    );
    await tester.pump(); // Save is offered on the frame after the change
    await tester.tap(find.byKey(_save));
    await _frames(tester);

    expect(money.layoutWrites, isEmpty,
        reason: 'the layout was never read, so there is nothing to write back');
    expect(money.pdfTemplate.header, 'Atelier du Marché');
    expect(money.pdfTemplate.addressWindow, AddressWindow.right);
    expect(workspace.workspaces.single.legalId, '812345678');
    expect(find.text('Legal identity saved.'), findsOneWidget);
    expect(find.byKey(_choice), findsNothing,
        reason: 'a window offered without the stored one would be a guess');
    expect(
      find.descendant(
        of: find.byKey(_field),
        matching: find.byKey(const ValueKey('read-failure')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Try again reads the layout again and the stored window shows',
      (tester) async {
    final money = _Money(read: () async => throw StateError('no answer'));
    await _open(tester, money);

    money.read = null;
    await tester.tap(find.descendant(
      of: find.byKey(_field),
      matching: find.byKey(const ValueKey('inline-banner-action')),
    ));
    await _frames(tester);

    expect(_shown(tester), 'right');
  });

  testWidgets('a stored window shows once a slow read answers, and a Save '
      'pressed before it writes no layout', (tester) async {
    final answer = Completer<InvoicePdfTemplate>();
    final money = _Money(read: () => answer.future);
    final workspace = await _open(tester, money);

    await tester.enterText(
      find.byKey(const ValueKey('legal-identity-legal-id')),
      '812345678',
    );
    await tester.pump(); // Save is offered on the frame after the change
    await tester.tap(find.byKey(_save));
    await _frames(tester);
    expect(money.layoutWrites, isEmpty);
    expect(workspace.workspaces.single.legalId, '812345678');
    expect(find.byKey(_choice), findsNothing,
        reason: 'still reading is not "follow the country"');

    answer.complete(_designed);
    await _frames(tester);

    expect(_shown(tester), 'right');
  });

  testWidgets('"follow the country" is saved, keeps the design, and is what '
      'the page shows when it is opened again', (tester) async {
    final money = _Money();
    await _open(tester, money);
    expect(_shown(tester), 'right');

    await tester.tap(find.byKey(_choice));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Follow the country').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_save));
    await tester.pumpAndSettle();

    expect(money.layoutWrites, hasLength(1));
    expect(money.pdfTemplate.addressWindow, isNull);
    expect(money.pdfTemplate.header, 'Atelier du Marché',
        reason: 'the window is the one thing this page changes in the layout');

    await tester.pageBack();
    await tester.pumpAndSettle();
    await _push(tester);

    expect(_shown(tester), '');
  });

  testWidgets('a Save that leaves the window as stored writes no layout',
      (tester) async {
    final money = _Money();
    final workspace = await _open(tester, money);

    await tester.enterText(
      find.byKey(const ValueKey('legal-identity-legal-id')),
      '812345678',
    );
    await tester.pump(); // Save is offered on the frame after the change
    await tester.tap(find.byKey(_save));
    await tester.pumpAndSettle();

    expect(workspace.workspaces.single.legalId, '812345678');
    expect(money.layoutWrites, isEmpty);
  });

  testWidgets('another window is written over the layout as it was read',
      (tester) async {
    final money = _Money();
    await _open(tester, money);

    await tester.tap(find.byKey(_choice));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Left (DIN 5008)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_save));
    await tester.pumpAndSettle();

    expect(money.layoutWrites.single.addressWindow, AddressWindow.left);
    expect(money.pdfTemplate.header, 'Atelier du Marché');
  });

  for (final mine in [true, false]) {
    testWidgets('somebody else moved the window meanwhile: asked before anything is saved, and '
        '${mine ? 'mine' : 'theirs'} is taken', (tester) async {
      final money = _Money();
      final workspace = await _open(tester, money);
      await tester.enterText(find.byKey(const ValueKey('legal-identity-legal-id')), '812345678');
      await _press(tester, find.byKey(_choice));
      await _press(tester, find.text('Left (DIN 5008)').last);
      money.pdfTemplate = money.pdfTemplate.copyWith(addressWindow: () => AddressWindow.off);
      await _press(tester, find.byKey(_save));
      expect(money.layoutWrites, isEmpty);
      expect(workspace.workspaces.single.legalId, isNot('812345678'));

      await _press(tester, find.byKey(ValueKey('design-moved-${mine ? 'mine' : 'theirs'}-address_window')));
      await _press(tester, find.byKey(const ValueKey('design-moved-submit')));
      expect(money.pdfTemplate.addressWindow, mine ? AddressWindow.left : AddressWindow.off);
      expect(money.pdfTemplate.header, 'Atelier du Marché');
      expect(workspace.workspaces.single.legalId, '812345678');
    });
  }
}
