// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The icon of a business: one shape, one colour and one mark wherever it is named, and never the shape of a person.
import 'dart:typed_data';

import 'package:deskilo/core/demo/seed/demo_logo.dart';
import 'package:deskilo/core/ui/business_icon.dart';
import 'package:deskilo/core/ui/me_kit/me_face.dart';
import 'package:deskilo/core/ui/me_kit/me_peek.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/presentation/messenger/conversation_face.dart';
import 'package:deskilo/features/workspace/application/set_workspace_emblem.dart';
import 'package:deskilo/features/workspace/application/workspace_symbol.dart';
import 'package:deskilo/features/workspace/domain/workspace_branding.dart';
import 'package:deskilo/features/workspace/presentation/widgets/business_icon_tile.dart';
import 'package:deskilo/features/workspace/presentation/widgets/workspace_avatar.dart';
import 'package:deskilo/features/workspace/presentation/widgets/workspace_emblem.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/real_async.dart';

/// The outermost decorated ground below [face]: what a person sees of its shape.
BoxDecoration shapeOf(WidgetTester tester, Finder face) => tester
    .widgetList<DecoratedBox>(find.descendant(of: face, matching: find.byType(DecoratedBox)))
    .map((box) => box.decoration)
    .whereType<BoxDecoration>()
    .firstWhere((ground) => ground.shape == BoxShape.circle || ground.borderRadius != null);

/// The page [faces] stand on, with what [repo] knows of the businesses.
Widget pageOf(FakeWorkspaceRepository repo, List<Widget> faces, {ThemeData? theme}) => ProviderScope(
  overrides: standardTestOverrides(workspace: repo),
  child: MaterialApp(
    theme: theme,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: SingleChildScrollView(child: Column(children: faces))),
  ),
);

/// Shows [page] until its pictures are decoded, which takes the engine real time.
Future<void> showPictures(WidgetTester tester, Widget page) async {
  await tester.pumpWidget(page);
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    for (final image in tester.widgetList<Image>(find.byType(Image)).toList()) {
      await precacheImage(image.image, tester.element(find.byType(Scaffold)));
    }
  });
  await tester.pumpAndSettle();
}

void main() {
  for (final pictured in [false, true]) {
    testWidgets('a business is a rounded square and a person a circle, in the switcher, in Me and in a message, '
        '${pictured ? 'with' : 'without'} a picture', (tester) async {
      // the switch of the colours is off: the icon does not ask for it
      final repo = FakeWorkspaceRepository.withWorkspace();
      final id = repo.workspaces.first.id, name = repo.workspaces.first.name;
      if (pictured) repo.emblems[id] = demoLogoPng;
      const places = ['switcher', 'me', 'message'];
      await showPictures(
        tester,
        pageOf(repo, [
          WorkspaceAvatar(key: const ValueKey('switcher'), workspace: repo.workspaces.first, radius: 12),
          BusinessFace(key: const ValueKey('me'), id: 'desk.example:$id', name: name, here: true),
          ConversationFace(
            key: const ValueKey('message'),
            kind: MessageContextKind.inquiryOut,
            title: name,
            business: id,
            here: true,
          ),
          const MeFace.person('Ada Martin', key: ValueKey('person')),
        ]),
      );
      final grounds = [for (final at in places) shapeOf(tester, find.byKey(ValueKey(at)))];
      for (final ground in grounds) {
        expect(ground.shape, BoxShape.rectangle);
        expect(ground.color, grounds.first.color, reason: 'one business, one colour');
      }
      expect(
        (grounds.first.borderRadius! as BorderRadius).topLeft.x,
        lessThan(12),
        reason: 'a small one is still no circle',
      );
      expect(shapeOf(tester, find.byKey(const ValueKey('person'))).shape, BoxShape.circle);
      expect(find.byType(RawImage), pictured ? findsNWidgets(places.length) : findsNothing);
      expect(
        find.byKey(const ValueKey('business-icon-letters')),
        pictured ? findsNothing : findsNWidgets(places.length),
      );
    });
  }

  testWidgets('a picture that cannot be read leaves the letters', (tester) async {
    final repo = FakeWorkspaceRepository.withWorkspace();
    repo.emblems[repo.workspaces.first.id] = Uint8List.fromList('no picture'.codeUnits);
    await tester.pumpWidget(pageOf(repo, [WorkspaceAvatar(workspace: repo.workspaces.first)]));
    await untilRealAndPumped(
      tester,
      () => tester.any(find.byKey(const ValueKey('business-icon-letters'))),
      what: 'the letters stand where the picture cannot be read',
    );
    tester.takeException();
    expect(find.byKey(const ValueKey('business-icon-letters')), findsOneWidget);
  });

  testWidgets('choosing letters keeps the picture, and removing the picture brings the letters back', (tester) async {
    final repo = FakeWorkspaceRepository.withWorkspace();
    final id = repo.workspaces.first.id;
    repo.emblems[id] = demoLogoPng;
    expect(
      await WorkspaceSymbols(repo).choose(workspaceId: id, text: 'dk', colourHex: symbolColours.first),
      SymbolOutcome.saved,
    );
    expect(repo.emblems[id], demoLogoPng);
    await Emblems(repo, (bytes, {section}) async => bytes).choose(workspaceId: id, bytes: demoLogoPng);
    expect(WorkspaceSymbol.of(repo.workspaces.first.branding)?.text, 'DK');
    await repo.clearWorkspaceEmblem(id);
    await tester.pumpWidget(pageOf(repo, [WorkspaceAvatar(workspace: repo.workspaces.first)]));
    await tester.pumpAndSettle();
    expect(find.text('DK'), findsOneWidget);
  });

  testWidgets('the picture in the menu has the corners of the icon', (tester) async {
    final repo = FakeWorkspaceRepository.withWorkspace();
    repo.emblems[repo.workspaces.first.id] = demoLogoPng;
    await showPictures(tester, pageOf(repo, [const WorkspaceEmblem()]));
    final edge = tester.widget<ClipRRect>(
      find.descendant(of: find.byType(WorkspaceEmblem), matching: find.byType(ClipRRect)),
    );
    expect(edge.borderRadius, BusinessIcon.cornersOf(tester.getSize(find.byType(Image)).height));
  });

  testWidgets('names of one sign, of emoji and in Arabic, and two that begin alike', (tester) async {
    final repo = FakeWorkspaceRepository.withWorkspace();
    await tester.pumpWidget(
      pageOf(repo, const [
        BusinessFace(id: 'a', name: 'X', here: true),
        BusinessFace(id: 'b', name: '🧘 🌿', here: true),
        BusinessFace(id: 'c', name: 'بيت العمل', here: true),
        BusinessFace(id: 'd', name: 'Studio Nord', here: true, size: 24),
        BusinessFace(id: 'e', name: 'Studio Sud', here: true, size: 24),
      ]),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final icons = tester.widgetList<BusinessIcon>(find.byType(BusinessIcon)).toList();
    expect(find.text('X'), findsOneWidget);
    expect(find.text('🧘🌿'), findsOneWidget);
    expect(find.text('با'), findsNothing, reason: 'two Arabic initials do not join into a word');
    expect([find.text('SN').evaluate().length, find.text('SS').evaluate().length], [1, 1]);
    expect(icons, hasLength(5));
  });

  testWidgets('the icon is chosen from its row; nobody without the right sees the row', (tester) async {
    final repo = FakeWorkspaceRepository.withWorkspace();
    await tester.pumpWidget(pageOf(repo, const [BusinessIconTile()]));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('business-icon-tile')));
    await tester.pumpAndSettle();
    expect(find.byType(BusinessIconEditor), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('business-icon-done')));
    await tester.pumpAndSettle();
    expect(find.byType(BusinessIconEditor), findsNothing);
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [...standardTestOverrides(workspace: repo), myPermissionsProvider.overrideWithValue(const {})],
        child: const MaterialApp(home: Scaffold(body: BusinessIconTile())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('business-icon-tile')), findsNothing);
  });

  testWidgets('a screen reader says the name once', (tester) async {
    final handle = tester.ensureSemantics();
    final repo = FakeWorkspaceRepository.withWorkspace();
    await tester.pumpWidget(
      pageOf(repo, const [
        MeFact.faced(BusinessFace(id: 'a', name: 'Studio Nord', here: true, size: MeFact.faceSize), 'Studio Nord'),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Studio Nord')), findsOneWidget);
    expect(find.bySemanticsLabel('SN'), findsNothing);
    handle.dispose();
  });
}
