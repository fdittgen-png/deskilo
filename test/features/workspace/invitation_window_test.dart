// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invitation that was made stays in its window: its code and its message, each with a button to copy, whatever became
// of the sharing. Only the person closes the window.
import 'dart:async';

import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/core/share/text_sharer.dart';
import 'package:deskilo/features/workspace/domain/invite_uri.dart';
import 'package:deskilo/features/workspace/presentation/widgets/invite_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The element of a [ValueKey] of the invitation.
Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  late FakeWorkspaceRepository repo;
  late List<String> shared;
  late List<String> copied;

  /// What the device answers when a text is shared.
  late TextShareOutcome answer;

  setUp(() => answer = TextShareOutcome.shared);

  /// Opens the invitation on a window of [size]; another app opens only where [opens].
  Future<void> open(WidgetTester tester, {Size size = const Size(390, 844), bool opens = true}) async {
    repo = FakeWorkspaceRepository.withWorkspace();
    shared = [];
    copied = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await pumpApp(
      tester,
      const Scaffold(body: SizedBox.shrink()),
      size: size,
      overrides: [
        ...standardTestOverrides(workspace: repo),
        linkLauncherProvider.overrideWithValue((uri) async => opens),
        textSharingProvider.overrideWithValue((text) async {
          shared.add(text);
          return answer;
        }),
      ],
    );
    await tester.pumpAndSettle();
    final page = tester.element(find.byType(Scaffold).first);
    unawaited(showInviteSheet(page, workspace: repo.workspaces.first, role: InviteRole.user));
    await tester.pumpAndSettle();
  }

  /// Presses the button of [key], scrolled to first.
  Future<void> press(WidgetTester tester, String key) async {
    await tester.ensureVisible(_key(key));
    await tester.pumpAndSettle();
    await tester.tap(_key(key));
    await tester.pumpAndSettle();
  }

  for (final size in const [Size(390, 844), Size(820, 1180), Size(1440, 900)]) {
    testWidgets('after sharing, the code and the message stand in the window, each to copy (${size.width})', (tester) async {
      await open(tester, size: size);
      await press(tester, 'invite-share');
      final code = repo.mintedInvitations.single.code;
      expect(find.text(code), findsOneWidget);
      expect(find.text(shared.single), findsOneWidget);
      await press(tester, 'invite-copy-code');
      await press(tester, 'invite-copy-message');
      expect(copied, [code, shared.single]);
      expect(tester.takeException(), isNull);
      await press(tester, 'sheet-close');
      expect(find.text(code), findsNothing);
    });
  }

  testWidgets('a device that cannot share says so, with the code and the message to copy', (tester) async {
    answer = TextShareOutcome.notPossible;
    await open(tester);
    await press(tester, 'invite-share');
    expect(_key('invite-not-shared'), findsOneWidget);
    expect(find.text('This device cannot share a text. Copy the message and send it yourself.'), findsOneWidget);
    expect(_key('invite-copy-message'), findsOneWidget);
    // it can after all: the sentence goes, and no second code was made
    answer = TextShareOutcome.shared;
    await press(tester, 'invite-share');
    expect(_key('invite-not-shared'), findsNothing);
    expect(repo.mintedInvitations, hasLength(1));
    expect(shared, hasLength(2));
  });

  testWidgets('once the code is made, the window closes without asking about what was typed', (tester) async {
    await open(tester);
    await tester.enterText(_key('invite-first-name'), 'Ben');
    await press(tester, 'invite-share');
    await press(tester, 'sheet-close');
    expect(_key('invite-copy-code'), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    expect(shared, hasLength(1));
  });

  testWidgets('sharing the person closed leaves the invitation as it was', (tester) async {
    answer = TextShareOutcome.closed;
    await open(tester);
    await press(tester, 'invite-share');
    expect(_key('invite-not-shared'), findsNothing);
    expect(find.text(repo.mintedInvitations.single.code), findsOneWidget);
  });

  testWidgets('the code can be made before anything is sent, and the message then carries that code', (tester) async {
    await open(tester);
    await press(tester, 'invite-make');
    final code = repo.mintedInvitations.single.code;
    expect(shared, isEmpty);
    expect(find.text(code), findsOneWidget);
    await press(tester, 'invite-share');
    expect(shared.single, contains(code));
    expect(repo.mintedInvitations, hasLength(1));
  });

  testWidgets('somebody else gets a code of their own', (tester) async {
    await open(tester);
    await tester.enterText(_key('invite-first-name'), 'Alice');
    await press(tester, 'invite-lang-fr');
    await press(tester, 'invite-make');
    // a number that no message can go to is refused under the field, which the next person does not see
    await press(tester, 'invite-another');
    await tester.enterText(_key('invite-phone-number'), '+0612345678');
    await press(tester, 'invite-sms');
    expect(find.text('This cannot be a phone number of the chosen country.'), findsOneWidget);
    await press(tester, 'invite-make');
    await press(tester, 'invite-another');
    expect(find.text('This cannot be a phone number of the chosen country.'), findsNothing);
    expect(tester.widget<ChoiceChip>(_key('invite-lang-en')).selected, isTrue);
    expect(tester.widget<EditableText>(find.descendant(of: _key('invite-first-name'), matching: find.byType(EditableText))).controller.text, isEmpty);
    await press(tester, 'invite-make');
    expect(repo.mintedInvitations.map((i) => i.code).toSet(), hasLength(3));
    expect(repo.mintedInvitations.last.firstName, isEmpty);
  });

  testWidgets('an app that does not open leaves the message on the clipboard and in the window', (tester) async {
    await open(tester, opens: false);
    await press(tester, 'invite-sms');
    expect(copied.single, contains(repo.mintedInvitations.single.code));
    expect(find.text(repo.mintedInvitations.single.code), findsOneWidget);
  });
}
