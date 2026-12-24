// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The settings of the workspace, section by section: the list first on a phone and beside the section at the desk, a
// link that opens one section, Save only where there is something to save, and a refused field brought to the front.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/go_route.dart';
import '../../helpers/screens/workspace_settings_screen.dart' show pumpWorkspaceSettings;
import '../../helpers/section_jump.dart';

const _save = Key('workspaceSettingsSave');
const _list = ValueKey('workspace-sections');
const _whatsapp = Key('workspaceSettingsWhatsappGroup');

/// The sections in the order of the list, "Business" first.
const _order = ['business', 'general', 'payments', 'community', 'appearance', 'membership', 'tools', 'danger'];

/// The row of section [id].
Finder _row(String id) => find.byKey(ValueKey('workspace-section-$id'));

/// Lets a section change, a dialog or a page move finish: fixed frames, as none of them runs longer.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// The settings at [width], on the page itself.
Future<void> _pump(WidgetTester tester, double width) =>
    pumpWorkspaceSettings(tester, expand: false, byRoute: true, size: Size(width, 900));

/// Whether Save can be pressed.
bool _mayPress(WidgetTester tester) => tester.widget<ButtonStyleButton>(find.byKey(_save)).onPressed != null;

void main() {
  for (final width in [390.0, 768.0]) {
    testWidgets('at ${width.toInt()} the page is the list, each row a full target, and a section stands alone', (
      tester,
    ) async {
      await _pump(tester, width);
      var top = 0.0;
      for (final id in _order) {
        final row = tester.getRect(_row(id));
        expect(row.height, greaterThanOrEqualTo(48), reason: id);
        expect(row.top, greaterThan(top), reason: '$id in its order');
        top = row.top;
      }
      expect(find.byKey(const ValueKey('business-kind-tile')), findsNothing);
      await tester.tap(_row('payments'));
      await _settle(tester);
      expect(find.byKey(_list), findsNothing);
      expect(find.widgetWithText(AppBar, 'Payments & billing'), findsOneWidget);
    });
  }

  testWidgets('at 1440 the list stands beside "Business", the first section', (tester) async {
    await _pump(tester, 1440);
    expect(find.byKey(_list), findsOneWidget);
    expect(find.byKey(const ValueKey('business-kind-tile')), findsOneWidget);
    expect(find.byKey(const ValueKey('workspace-section-back')), findsNothing);
  });

  testWidgets('a link opens its section, and its back leads to the list', (tester) async {
    await _pump(tester, 390);
    await goToRoute(tester, '/workspace-settings?section=payments');
    await _settle(tester);
    expect(find.byKey(const Key('workspaceSettingsPaymentMethods')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.byKey(_list), findsOneWidget);
    expect(find.byKey(const Key('workspaceSettingsPaymentMethods')), findsNothing);
  });

  testWidgets('a section left far down opens at its top again', (tester) async {
    await pumpWorkspaceSettings(tester, expand: false, byRoute: true, size: const Size(390, 500));
    await tester.tap(_row('community'));
    await _settle(tester);
    final top = tester.getTopLeft(find.text('WhatsApp group')).dy;
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -300));
    await _settle(tester);
    await tapSection(tester, 'workspace-section-community');
    await _settle(tester);
    expect(tester.getTopLeft(find.text('WhatsApp group')).dy, top);
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('Save at ${width.toInt()}: not in "Business", waiting in "General", ready after a change', (tester) async {
      await _pump(tester, width);
      await tapSection(tester, 'workspace-section-business');
      await _settle(tester);
      expect(find.byKey(_save), findsNothing);
      await tapSection(tester, 'workspace-section-general');
      await _settle(tester);
      expect(_mayPress(tester), isFalse);
      await tapSection(tester, 'workspace-section-community');
      await _settle(tester);
      await tester.enterText(find.byKey(_whatsapp), 'https://chat.whatsapp.com/abc');
      await tester.pump();
      expect(_mayPress(tester), isTrue);
      await tapSection(tester, 'workspace-section-business');
      await _settle(tester);
      expect(_mayPress(tester), isTrue, reason: 'something is unsaved');
    });
  }

  testWidgets('a refused field of another section is brought to the front at 390', (tester) async {
    await _pump(tester, 390);
    await tapSection(tester, 'workspace-section-community');
    await _settle(tester);
    await tester.enterText(find.byKey(_whatsapp), 'https://example.invalid/');
    await tapSection(tester, 'workspace-section-business');
    await _settle(tester);
    expect(find.byKey(_whatsapp), findsNothing);
    await tester.tap(find.byKey(_save));
    await _settle(tester);
    expect(find.text('Must be a chat.whatsapp.com invite link').hitTestable(), findsOneWidget);
  });

  testWidgets('a country nobody can save is refused in its own section', (tester) async {
    await _pump(tester, 390);
    await tapSection(tester, 'workspace-section-general');
    await _settle(tester);
    final country = find.descendant(
      of: find.byKey(const Key('workspaceSettingsCountry')),
      matching: find.byType(EditableText),
    );
    await tester.enterText(country, 'Nowhereland');
    await tester.pump();
    await tapSection(tester, 'workspace-section-tools');
    await _settle(tester);
    await tester.tap(find.byKey(_save));
    await _settle(tester);
    expect(find.byKey(const Key('workspaceSettingsCountry')).hitTestable(), findsOneWidget);
  });

  for (final (width, beside) in [(390.0, false), (768.0, true)]) {
    testWidgets('currency and time zone at ${width.toInt()}: ${beside ? 'side by side' : 'one column'}', (tester) async {
      await _pump(tester, width);
      await tapSection(tester, 'workspace-section-general');
      await _settle(tester);
      final currency = tester.getTopLeft(find.byKey(const Key('workspaceSettingsCurrency')));
      final zone = tester.getTopLeft(find.byKey(const Key('workspaceSettingsTimezone')));
      expect(zone.dy == currency.dy, beside);
      expect(zone.dx > currency.dx, beside);
    });
  }
}
