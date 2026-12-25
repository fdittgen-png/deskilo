// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S6 -- the messenger's peer banner: a page that holds the messenger may give a conversation with one person a
// line under its header (Me shows the businesses we share there). Passed, it renders under the head and above the
// messages, for that person; not passed, the thread is as it was.
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/presentation/messenger/conversation_pane.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

FakeMessengerRepository _messenger() => FakeMessengerRepository()
  ..inboxRows.add({
    'context_kind': 'account',
    'context_id': 'c-ana',
    'title': 'Ana',
    'peer_id': 'ana',
    'last_at': '2026-07-15T08:00:00Z',
  })
  ..threads[FakeMessengerRepository.threadKey(
    MessageContextKind.account,
    'c-ana',
  )] = [
    ContextMessage(
      id: 'm-ana',
      kind: MessageKind.accountMessage,
      body: 'Are you in tomorrow?',
      mine: false,
      authorName: 'Ana',
      createdAt: DateTime.utc(2026, 7, 15, 7),
    ),
  ];

Future<void> _openAna(
  WidgetTester tester, {
  Widget? Function(String peer)? banner,
}) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: standardTestOverrides(messenger: _messenger()),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: AdaptiveMessenger(peerBanner: banner)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(_key('inbox-entry-c-ana'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a passed banner renders under the header, for that person', (
    tester,
  ) async {
    await _openAna(
      tester,
      banner: (peer) => Text('with $peer', key: const ValueKey('banner')),
    );
    expect(find.text('with ana'), findsOneWidget);
    // the head is one line: the name of the person and the three dots of the conversation
    for (final part in ['agroup-title', 'context-thread-more']) {
      final header = find.descendant(of: _key('context-thread'), matching: _key(part));
      expect(
        tester.getTopLeft(_key('banner')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(header).dy),
        reason: part,
      );
    }
    expect(
      tester.getTopLeft(_key('banner')).dy,
      lessThan(tester.getTopLeft(find.text('Are you in tomorrow?')).dy),
    );
  });

  testWidgets('no banner passed: the thread is as it was', (tester) async {
    await _openAna(tester);
    expect(_key('context-thread'), findsOneWidget);
    expect(_key('banner'), findsNothing);
    expect(find.text('Are you in tomorrow?'), findsOneWidget);
  });
}
