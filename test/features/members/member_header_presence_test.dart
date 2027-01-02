// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: "never seen" is said only of a person the server knows never signed in; where the time is hidden or unknown the
// card says nothing of it.
import 'package:deskilo/features/members/domain/directory_status.dart';
import 'package:deskilo/features/members/presentation/widgets/member_header_cards.dart';
import 'package:deskilo/features/profile/domain/profile_projection.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2027, 1, 2, 10);

/// The card of a person the server answers [community] about.
Future<void> _pump(WidgetTester tester, Map<String, Object?> community) async {
  final profile = profileFromProjection({
    'id': 'u-1',
    'purposes': ['community'],
    'community': {'display_name': 'Ann', ...community},
  });
  await tester.pumpWidget(ProviderScope(
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: MemberHeaderCard(
          member: const Member(id: 'm-1', workspaceId: 'ws-1', userId: 'u-1', isOwner: false, isAdmin: false, status: MemberStatus.active),
          name: 'Ann',
          isSelf: false,
          avatarPath: null,
          statusText: '',
          presence: resolveDirectoryPresence(
            lastSeenAt: profile.lastSeenAt,
            now: _now,
            onlineWindow: const Duration(minutes: 10),
          ),
          neverSeen: profile.neverSeen,
          now: _now,
        ),
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  const words = ValueKey('member-page-presence');

  testWidgets('a hidden or unknown time says nothing', (tester) async {
    await _pump(tester, {});
    expect(find.byKey(words), findsNothing);
  });

  testWidgets('who never signed in is said so', (tester) async {
    await _pump(tester, {'never_seen': true});
    expect(find.text('Not seen yet'), findsOneWidget);
  });

  testWidgets('a known time is said', (tester) async {
    await _pump(tester, {'last_seen_at': '2027-01-01T10:00:00Z'});
    expect(find.byKey(words), findsOneWidget);
  });
}
