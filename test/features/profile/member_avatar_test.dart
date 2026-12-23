// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The letters in a member's circle are that member's own, with or without an
// account: the front desk adds people who never sign in.
import 'package:deskilo/features/profile/presentation/widgets/member_avatar.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/widgets/conversation_avatar.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A member [id] who joined on [day] and signs in as [userId]; empty: never.
Member _member(String id, {required int day, String userId = ''}) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: userId,
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
  joinedAt: DateTime(2026, 5, 10 + day),
);

void main() {
  testWidgets('two people without an account show their own initials', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.uniqueMonograms}),
          workspaceMembersProvider.overrideWith(
            (ref) async => [
              _member('hugo', day: 1),
              _member('ines', day: 2),
              _member('marc', day: 3, userId: 'user-marc'),
            ],
          ),
          memberNamesProvider.overrideWith(
            (ref) async => {'hugo': 'Hugo Leroy', 'ines': 'Ines Arnaud', 'marc': 'Marc Petit'},
          ),
          memberProfilesProvider.overrideWith((ref) async => const {}),
        ],
        child: const MaterialApp(
          home: Column(
            children: [
              MemberAvatarByMember(memberId: 'hugo', name: 'Hugo Leroy'),
              MemberAvatarByMember(memberId: 'ines', name: 'Ines Arnaud'),
              MemberAvatarByMember(memberId: 'marc', name: 'Marc Petit'),
              // the same person, known by the account of a badge
              MemberAvatarOfAccount(userId: 'user-marc', name: 'Marc Petit', avatarPath: null),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MemberAvatar), findsNWidgets(4));
    expect(find.text('HL'), findsOneWidget);
    expect(find.text('IA'), findsOneWidget);
    expect(find.text('MP'), findsNWidgets(2));
  });
}
