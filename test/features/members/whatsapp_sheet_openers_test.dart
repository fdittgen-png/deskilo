// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet with a text for a WhatsApp group and the question before a mark, opened by themselves: leaving either changes nothing.
import 'package:deskilo/features/members/domain/whatsapp_group.dart';
import 'package:deskilo/features/members/presentation/widgets/whatsapp_group_dialogs.dart';
import 'package:deskilo/features/members/presentation/widgets/whatsapp_send_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/whatsapp_groups.dart';

void main() {
  /// A page with one button that does [open].
  Future<void> show(WidgetTester tester, Future<void> Function(BuildContext context) open) async {
    await pump(
      tester,
      Builder(builder: (context) => TextButton(key: const ValueKey('open'), onPressed: () => open(context), child: const Text('Open'))),
      groupsFor('student'),
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
  }

  testWidgets('the sheet shows the text and the group; left without a step, nothing is copied', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    var closed = false;
    await show(tester, (context) async {
      await showWhatsappSendSheet(context, (
        workspaceId: 'w',
        groups: const <WhatsappAudienceChoice>[(id: 'yoga', name: 'Yoga group')],
        about: 'Yoga Flow, Monday',
        link: 'https://app.test/#/sessions/book',
      ));
      closed = true;
    });
    expect(find.textContaining('Yoga group'), findsOneWidget);
    expect(tester.widget<EditableText>(find.byType(EditableText).first).controller.text, contains('Yoga Flow, Monday'));
    Navigator.of(tester.element(find.byType(EditableText).first)).pop();
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(copied, isEmpty);
  });

  testWidgets('the question before a mark answers yes only when the person says so', (tester) async {
    final said = <bool>[];
    await show(tester, (context) async => said.add(await askWhatsappGroupJoined(context)));
    await tester.tap(find.byKey(const ValueKey('whatsapp-group-joined-no')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('whatsapp-group-joined-yes')));
    await tester.pumpAndSettle();
    expect(said, [false, true]);
  });
}
