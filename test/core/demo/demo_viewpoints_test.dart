// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo calls the visitor what they are in the business that is open. The person who is a member of the coworking space
// owns the grocery shop and the consultancy, and the bar, the choice of viewpoints and the examples say so; and every
// business opens for a link, as the person it names or, where they do not belong to it, as the one who does the most there.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/demo_examples.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_post.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/demo_viewpoints.dart';
import 'package:deskilo/core/demo/presentation/demo_environment.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';

/// A fixed number of frames: the Demo keeps timers and streams alive.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  test('a person is in each business what its list of members says', () {
    final demo = DemoFixture.build();
    DemoPost? bruno(String id) => demo.postOf(DemoPersona.member, id);
    expect(
      [
        bruno(demoFirstSpaceId),
        bruno(demoShopSpaceId),
        bruno(demoFreelancerSpaceId),
        bruno(demoPracticeSpaceId),
        bruno(demoStudioSpaceId),
      ],
      [DemoPost.member, DemoPost.owner, DemoPost.owner, DemoPost.member, null],
    );
    for (final persona in DemoPersona.values) {
      expect(
        demo.postOf(persona, demoFirstSpaceId),
        demoFirstPost(persona),
        reason: persona.name,
      );
    }
  });

  test('every business opens for a link, whoever it names', () {
    final demo = DemoFixture.build();
    for (final key in DemoSpaceKey.values) {
      // the house abroad has nobody before the visitor adds it, and no link names it
      if (key == DemoSpaceKey.house) continue;
      for (final asked in DemoPersona.values) {
        final opens = demo.whoOpens(key.id, asked);
        expect(
          demo.postOf(opens, key.id),
          isNotNull,
          reason: '${key.name} for ${asked.name}',
        );
        if (demo.postOf(asked, key.id) != null) {
          expect(opens, asked, reason: 'the person named, where they belong');
        }
      }
    }
    expect(
      demo.whoOpens(demoShopSpaceId, DemoPersona.owner),
      DemoPersona.member,
      reason: 'its owner',
    );
    expect(
      demo.whoOpens(demoStudioSpaceId, DemoPersona.member),
      DemoPersona.owner,
    );
  });

  test('the examples of the one-person businesses speak of their owner, in every language', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      for (final who in [
        l10n.demoExampleShopWho,
        l10n.demoExampleConsultancyWho,
      ]) {
        expect(
          who,
          isNot(
            matches(
              RegExp('membr|member|mitglied|miembr', caseSensitive: false),
            ),
          ),
          reason: '$locale',
        );
      }
    }
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    expect(
      [
        en.demoExampleShopWho,
        en.demoExampleConsultancyWho,
        en.demoExamplePracticeWho,
      ],
      [
        'As the owner of a grocery shop',
        'As the owner of a consultancy',
        'As the owner of a practice',
      ],
    );
  });

  const said = <(DemoLink, String)>[
    (
      DemoLink(
        persona: DemoPersona.member,
        workspaceId: demoFirstSpaceId,
        to: '/reserve',
      ),
      'A member',
    ),
    (
      DemoLink(
        persona: DemoPersona.member,
        workspaceId: demoShopSpaceId,
        to: '/stock',
      ),
      'The owner',
    ),
    (
      DemoLink(
        persona: DemoPersona.member,
        workspaceId: demoFreelancerSpaceId,
        to: '/workspace-overview',
      ),
      'The owner',
    ),
    (
      DemoLink(
        persona: DemoPersona.owner,
        workspaceId: demoPracticeSpaceId,
        to: '/calendar',
      ),
      'The owner',
    ),
  ];
  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'the bar names the person after the open business at ${width.toInt()} dp',
      (tester) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        for (final (link, who) in said) {
          final journey = DemoJourney.start(persona: link.persona!);
          journey.root.read(pendingDemoLinkProvider.notifier).hold(link);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              key: UniqueKey(),
              container: journey.root,
              child: const DeskiloRoot(),
            ),
          );
          await _frames(tester);
          final bar = find.byKey(DemoControls.viewAsKey);
          // a phone shows the name alone
          expect(
            find.descendant(
              of: bar,
              matching: find.text(width < 600 ? who : 'View as: $who'),
            ),
            findsOneWidget,
            reason: '${link.workspaceId}',
          );
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          journey.dispose();
        }
      },
    );
  }

  /// What the choice of viewpoints says once [link] is open.
  Future<Map<DemoPersona, String>> choices(
    WidgetTester tester,
    DemoLink link,
  ) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final journey = DemoJourney.start(persona: link.persona!);
    addTearDown(journey.dispose);
    journey.root.read(pendingDemoLinkProvider.notifier).hold(link);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: journey.root,
        child: const DeskiloRoot(),
      ),
    );
    await _frames(tester);
    await tester.tap(find.byKey(DemoControls.viewAsKey));
    await _frames(tester);
    return {
      for (final p in DemoControls.personas)
        p:
            (tester
                        .widget<ChoiceChip>(
                          find.byKey(DemoControls.viewAsOption(p)),
                        )
                        .label
                    as Text)
                .data!,
    };
  }

  testWidgets(
    'in the choice of viewpoints a person says where they are, when it is not here',
    (tester) async {
      expect(await choices(tester, DemoExample.shop.link), {
        DemoPersona.owner: 'Ada Lindqvist · The owner · Atelier du Marché',
        DemoPersona.admin:
            'Chiara Rossi · An administrator · Atelier du Marché',
        DemoPersona.member: 'Bruno Kessler · The owner',
        DemoPersona.kiosk: 'The kiosk tablet · Atelier du Marché',
      });
    },
  );

  testWidgets('two members of one business are told apart by their names', (
    tester,
  ) async {
    final said = await choices(
      tester,
      const DemoLink(
        persona: DemoPersona.owner,
        workspaceId: demoSecondSpaceId,
        to: '/setup',
      ),
    );
    expect(
      [said[DemoPersona.owner], said[DemoPersona.member]],
      ['Ada Lindqvist · A member', 'Bruno Kessler · A member'],
    );
  });

  test('the four choices differ in every business and every language', () async {
    final demo = DemoFixture.build();
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      for (final key in DemoSpaceKey.values) {
        final said = [
          for (final p in DemoControls.personas)
            DemoControls.choiceLabel(l10n, p, demo.viewpointOf(p, key.id)),
        ];
        expect(said.toSet(), hasLength(4), reason: '$locale ${key.name} $said');
      }
    }
  });
}
