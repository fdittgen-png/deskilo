// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The icon a business chose is only taken from its own installation: every server gives its ids itself, so the same id on
// another one says nothing about whose business it is.
import 'dart:typed_data';

import 'package:deskilo/app/business_icon_wiring.dart';
import 'package:deskilo/core/demo/seed/demo_logo.dart';
import 'package:deskilo/core/ui/business_icon.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/directory/presentation/messenger/conversation_face.dart';
import 'package:deskilo/features/directory/presentation/place_look.dart';
import 'package:deskilo/features/workspace/presentation/widgets/workspace_avatar.dart';
import 'package:deskilo/features/workspace/providers/operation_context_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

void main() {
  testWidgets('a listed business of another server with the id of mine shows its own initials, and mine its picture',
      (tester) async {
    final repo = FakeWorkspaceRepository.withWorkspace();
    final mine = repo.workspaces.first;
    repo.emblems[mine.id] = demoLogoPng;
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(workspace: repo),
        child: MaterialApp(
          home: Column(
            children: [
              WorkspaceAvatar(key: const ValueKey('mine'), workspace: mine),
              PlaceFace(
                PublicWorkspace(mine.id, 'https://other.example', 'key', const {'name': 'Quai Vert'}),
                keys: 'listed',
              ),
              for (final here in [true, false])
                ConversationFace(
                  key: ValueKey('asked-$here'),
                  kind: MessageContextKind.inquiryOut,
                  title: 'Quai Vert',
                  business: mine.id,
                  here: here,
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    BusinessIcon iconIn(String key) => tester.widget<BusinessIcon>(
      find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(BusinessIcon)),
    );
    expect(iconIn('mine').picture, demoLogoPng);
    expect(iconIn('listed-initial').picture, isNull);
    expect(iconIn('listed-initial').letters, isNull);
    expect(iconIn('asked-true').picture, demoLogoPng);
    expect(iconIn('asked-false').picture, isNull);
    expect(find.text('QV'), findsAtLeastNWidgets(2));
  });

  testWidgets('a booking shows the chosen icon of a business only where its installation is the person\'s own',
      (tester) async {
    final repo = FakeWorkspaceRepository.withWorkspace();
    final id = repo.workspaces.first.id;
    repo.emblems[id] = demoLogoPng;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(workspace: repo),
          businessIconFromApp,
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) => Column(
              children: [
                for (final (key, from) in [
                  ('home', ref.watch(personalContextProvider).value?.homeInstallationId ?? 'not known yet'),
                  ('other', 'other'),
                ])
                  KeyedSubtree(
                    key: ValueKey(key),
                    child: ref.watch(businessIconOfProvider)(id: id, name: 'Quai Vert', installation: from, size: 24),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Uint8List? pictureIn(String key) => tester
        .widget<BusinessIcon>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(BusinessIcon)))
        .picture;
    expect(pictureIn('home'), demoLogoPng);
    expect(pictureIn('other'), isNull);
  });
}
