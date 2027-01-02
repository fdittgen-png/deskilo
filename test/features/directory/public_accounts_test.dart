// SPDX-License-Identifier: AGPL-3.0-or-later
// #1791: real UI affordances publish/search a page, opt into an account inbox
// and edit employment independently of permissions. SQL tests own authorization.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:deskilo/core/public_network/public_network_negotiator.dart';
import 'package:deskilo/core/ui/kit/form_scroll.dart';
import 'package:deskilo/core/ui/me_kit/me_entry.dart';
import 'package:deskilo/features/auth/presentation/screens/auth_screen.dart';
import 'package:deskilo/features/directory/domain/directory_location.dart';
import 'package:deskilo/features/directory/domain/discovery_paging.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/directory/presentation/account_messenger_screen.dart';
import 'package:deskilo/features/directory/presentation/directory_map.dart';
import 'package:deskilo/features/directory/presentation/directory_screen.dart';
import 'package:deskilo/features/directory/presentation/member_employment_tile.dart';
import 'package:deskilo/features/directory/presentation/public_page_editor.dart';
import 'package:deskilo/features/directory/presentation/public_workspace_view.dart';
import 'package:deskilo/features/directory/providers/directory_location_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/device_answers.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Future<void> showPortal(
  WidgetTester tester,
  Widget child, {
  FakeDirectoryRepository? directory,
  FakeAccountContactRepository? contacts,
  FakeMessengerRepository? messenger,
}) async {
  await pumpApp(tester, child, overrides: standardTestOverrides(
        auth: FakeAuthRepository.signedIn(),
        directory: directory,
        contacts: contacts,
        messenger: messenger,
      ));
  await tester.pumpAndSettle();
}

class _BlankTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aX1sAAAAASUVORK5CYII=',
        ),
      );
}

void main() {
  setUp(leaveTheFolderQuestionOpen);

  testWidgets(
    'signed-out visitor can open public discovery from the existing sign-in form',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/auth',
        routes: [
          GoRoute(path: '/auth', builder: (_, state) => const AuthScreen(demoEntry: SizedBox.shrink())),
          GoRoute(
            path: '/discover',
            builder: (_, state) => const DirectoryScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: standardTestOverrides(auth: FakeAuthRepository()),
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final entry = find.byKey(const ValueKey('auth-discover'));
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.byType(DirectoryScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'map marker selects its public workspace without a network request',
    (tester) async {
      const workspace = PublicWorkspace('ws', 'https://host.example', '', {
        'name': 'Map office',
        'latitude': '48.86',
        'longitude': '2.35',
      });
      PublicWorkspace? selected;
      await showPortal(
        tester,
        Scaffold(
          body: DirectoryMap(
            workspaces: const [workspace],
            selected: null,
            onSelect: (value) => selected = value,
            tileProvider: _BlankTiles(),
          ),
        ),
      );
      await tester.tap(find.text('Map office'));
      await tester.pump();
      expect(selected, same(workspace));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('map follows selection and asynchronously replaced coordinates', (tester) async {
    const first = PublicWorkspace('one', 'https://host.example', '', {
      'name': 'First', 'latitude': '48.86', 'longitude': '2.35',
    });
    const second = PublicWorkspace('two', 'https://host.example', '', {
      'name': 'Second', 'latitude': '43.46', 'longitude': '3.42',
    });
    Future<void> show(List<PublicWorkspace> rows, String? selected) => showPortal(
      tester,
      Scaffold(body: DirectoryMap(workspaces: rows, selected: selected,
        onSelect: (_) {}, tileProvider: _BlankTiles())),
    );
    await show([first, second], 'https://host.example/one');
    final controller = MapController.of(tester.element(find.byType(TileLayer)));
    expect(controller.camera.center.latitude, closeTo(48.86, .001));
    await show([first, second], 'https://host.example/two');
    expect(controller.camera.center.latitude, closeTo(43.46, .001));
    await show([first], null);
    expect(controller.camera.center.latitude, closeTo(48.86, .001));
    expect(tester.takeException(), isNull);
  });

  testWidgets('address-only result appears after lookup and recenter restores it', (tester) async {
    const workspace = PublicWorkspace('address', 'https://host.example', '', {
      'name': 'Address office', 'address': 'Public street',
    });
    final answer = Completer<DirectoryLocation?>();
    await pumpApp(tester, Scaffold(body: DirectoryMap(
      workspaces: const [workspace], selected: null,
      onSelect: (_) {}, tileProvider: _BlankTiles(),
    )), overrides: [
      directoryAddressLocationProvider('Public street').overrideWith((ref) => answer.future),
    ]);
    await tester.pump();
    expect(find.text('Locating the public address…'), findsOneWidget);
    answer.complete(const DirectoryLocation(43.46, 3.42, label: 'Public street'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Approximate address location'), findsOneWidget);
    expect(find.text('Address office'), findsOneWidget);
    final controller = MapController.of(tester.element(find.byType(TileLayer)));
    expect(controller.camera.center.latitude, closeTo(43.46, .001));
    controller.move(const LatLng(48, 2), 8);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('directory-map-recenter')));
    await tester.pumpAndSettle(); // the camera glides back
    expect(controller.camera.center.latitude, closeTo(43.46, .001));
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed location can retry and an old answer cannot replace a selection', (tester) async {
    const old = PublicWorkspace('old', 'https://host.example', '', {
      'name': 'Old', 'address': 'Old address',
    });
    const next = PublicWorkspace('next', 'https://host.example', '', {
      'name': 'Next', 'address': 'Next address',
    });
    final oldAnswer = Completer<DirectoryLocation?>();
    var attempts = 0;
    String? selected = 'https://host.example/old';
    late StateSetter update;
    await pumpApp(tester, Scaffold(body: StatefulBuilder(builder: (context, set) {
      update = set;
      return DirectoryMap(workspaces: const [old, next], selected: selected,
        onSelect: (_) {}, tileProvider: _BlankTiles());
    })), overrides: [
      directoryAddressLocationProvider('Old address').overrideWith((ref) => oldAnswer.future),
      directoryAddressLocationProvider('Next address').overrideWith((ref) async {
        if (++attempts == 1) throw StateError('offline');
        return const DirectoryLocation(43.46, 3.42, label: 'Next address');
      }),
    ]);
    await tester.pump();
    update(() => selected = 'https://host.example/next');
    await tester.pumpAndSettle();
    expect(find.textContaining('Location unavailable'), findsOneWidget);
    await tester.tap(find.byTooltip('Try again'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    oldAnswer.complete(const DirectoryLocation(48.86, 2.35, label: 'Old address'));
    await tester.pumpAndSettle();
    final controller = MapController.of(tester.element(find.byType(TileLayer)));
    expect(controller.camera.center.latitude, closeTo(43.46, .001));
    expect(find.text('Next'), findsOneWidget);
    // #2473 — the old answer places its own pin far away; the camera stays
    // on the selection, so that pin is out of view.
    expect(find.text('Old'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every workspace without coordinates gets a pin once its address '
      'resolves; close ones fold into a count (#2473)', (tester) async {
    const a = PublicWorkspace('a', 'https://host.example', '', {
      'name': 'Alpha', 'address': 'Street A',
    });
    const b = PublicWorkspace('b', 'https://host.example', '', {
      'name': 'Beta', 'address': 'Street B',
    });
    const c = PublicWorkspace('c', 'https://host.example', '', {
      'name': 'Gamma', 'address': 'Street C',
    });
    await pumpApp(tester, Scaffold(body: DirectoryMap(
      workspaces: const [a, b, c], selected: null,
      onSelect: (_) {}, tileProvider: _BlankTiles(),
    )), overrides: [
      directoryAddressLocationProvider('Street A').overrideWith(
          (ref) async => const DirectoryLocation(43.46, 3.42, label: 'A')),
      directoryAddressLocationProvider('Street B').overrideWith(
          (ref) async => const DirectoryLocation(48.86, 2.35, label: 'B')),
      directoryAddressLocationProvider('Street C').overrideWith(
          (ref) async => const DirectoryLocation(48.8601, 2.3501, label: 'C')),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);
    expect(find.byKey(const ValueKey('directory-pin-https://host.example/b')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unselected workspace whose lookup fails says so (#2473)',
      (tester) async {
    const a = PublicWorkspace('a', 'https://host.example', '', {
      'name': 'Alpha', 'address': 'Street A',
    });
    const b = PublicWorkspace('b', 'https://host.example', '', {
      'name': 'Beta', 'address': 'Street B',
    });
    await pumpApp(tester, Scaffold(body: DirectoryMap(
      workspaces: const [a, b], selected: null,
      onSelect: (_) {}, tileProvider: _BlankTiles(),
    )), overrides: [
      directoryAddressLocationProvider('Street A').overrideWith(
          (ref) async => const DirectoryLocation(43.46, 3.42, label: 'A')),
      directoryAddressLocationProvider('Street B')
          .overrideWith((ref) async => throw StateError('offline')),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.byKey(const ValueKey('directory-pins-missing')), findsOneWidget);
    expect(find.textContaining('1 place could not be put'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('locate card action opens the map without opening workspace details', (tester) async {
    const workspace = PublicWorkspace('unlocated', 'https://host.example', '', {
      'name': 'No address yet',
    });
    final repository = FakeDirectoryRepository()
      ..cards.addAll([
        for (var i = 0; i < 20; i++)
          PublicWorkspace('row-$i', 'https://host.example', '', {'name': 'Office $i'}),
        workspace,
      ]);
    await showPortal(tester, const DirectoryScreen(), directory: repository);
    // The list is the first face; these walk it.
    final locate = find.byKey(const ValueKey('directory-locate-https://host.example/unlocated'));
    await tester.scrollUntilVisible(locate, 400, scrollable: find.descendant(
      of: find.byType(ListView), matching: find.byType(Scrollable)).first);
    await tester.pumpAndSettle();
    await tester.tap(locate);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('directory-map-continue')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(DirectoryMap), findsOneWidget);
    expect(tester.getTopLeft(find.byType(DirectoryMap)).dy, greaterThanOrEqualTo(0));
    expect(find.textContaining('Location unavailable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('owner publishes and previews the same public page at 320px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = FakeDirectoryRepository();
    await showPortal(tester, const PublicPageEditor(), directory: repo);
    await tester.tap(find.byType(SwitchListTile));
    await tester.enterText(
      find.widgetWithText(TextField, 'Description'),
      'A welcoming office',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    final save = find.text('Save and preview the external view');
    await tester.scrollUntilVisible(
      save,
      400,
      scrollable: find
          .descendant(
            of: find.byType(FormScroll),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(repo.pages.values.single['published'], isTrue);
    expect(find.text('A welcoming office'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'search and open public workspace shows owner and published details',
    (tester) async {
      final repo = FakeDirectoryRepository()
        ..cards.add(
          const PublicWorkspace(
            'space',
            'https://host.example',
            'sb_publishable_test',
            {
              'name': 'Quiet office',
              'address': '10 Main Street',
              'host_type': 'person',
              'contacts': [
                {'name': 'Alice', 'owner': true, 'available': false},
              ],
            },
          ),
        );
      await showPortal(tester, const DirectoryScreen(), directory: repo);
      await tester.enterText(find.byType(TextField), 'Quiet');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('directory-view-https://host.example/space')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Run by a person'), findsOneWidget);
      final told = find.descendant(of: find.byType(PublicWorkspaceView), matching: find.byType(ListView));
      await tester.scrollUntilVisible(find.text('Alice'), 200,
          scrollable: find.descendant(of: told, matching: find.byType(Scrollable)).first);
      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('Owner'), findsOneWidget);
    },
  );
  testWidgets(
    'DISC-04: a card withdrawn since the search says so and offers nothing '
    'to act on',
    (tester) async {
      const card = PublicWorkspace(
        'gone',
        'https://host.example',
        'sb_publishable_test',
        {
          'name': 'Closed office',
          'host_type': 'company',
          'contacts': [
            {'user_id': 'u1', 'name': 'Alice', 'owner': true, 'available': true},
          ],
        },
      );
      final repo = FakeDirectoryRepository()..cards.add(card);
      await showPortal(tester, const DirectoryScreen(), directory: repo);
      repo.cards.clear();
      await tester.tap(
        find.byKey(const ValueKey('directory-view-https://host.example/gone')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('public-workspace-withdrawn')),
        findsOneWidget,
      );
      expect(find.text('This place is no longer published.'), findsOneWidget);
      expect(find.byKey(const ValueKey('write-to-hosts')), findsNothing);
      expect(find.text('Ask to join'), findsNothing);
      expect(find.byTooltip('Chat'), findsNothing);
      expect(repo.requests, isEmpty);
    },
  );
  testWidgets(
    '#1847 a still-published card offers its actions, and a source that '
    'answered an uninterpretable card is named',
    (tester) async {
      final repo = _IncompatibleDirectory()
        ..cards.add(
          const PublicWorkspace(
            'open',
            'https://host.example',
            'sb_publishable_test',
            {'name': 'Open office', 'host_type': 'company'},
          ),
        );
      // the filters above the list take room: a taller window keeps the card
      // in reach of a tap
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await showPortal(tester, const DirectoryScreen(), directory: repo);
      expect(
        find.byKey(const ValueKey('directory-incompatible')),
        findsOneWidget,
      );
      expect(find.textContaining('https://host.example'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('directory-view-https://host.example/open')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('public-workspace-withdrawn')),
        findsNothing,
      );
      expect(find.text('Ask to join'), findsOneWidget);
    },
  );
  testWidgets(
    '#1847 B an action the app could not negotiate with that server is '
    'refused before anything is sent, and says so',
    (tester) async {
      // The test registry's own origin: no connection dialog in between.
      const card = PublicWorkspace(
        'newer',
        'https://demo.invalid',
        'sb_publishable_test',
        {'name': 'Newer office', 'host_type': 'company'},
      );
      final repo = FakeDirectoryRepository()
        ..cards.add(card)
        ..refuseApply = const PublicActionRefusal(
          'workspace.profile.request',
          PublicRefusalReason.versionUnsupported,
        );
      await showPortal(tester, const DirectoryScreen(), directory: repo);
      await tester.tap(
        find.byKey(const ValueKey('directory-view-https://demo.invalid/newer')),
      );
      await tester.pumpAndSettle();
      final request = find.text('Ask to join');
      await tester.ensureVisible(request);
      await tester.tap(request);
      await tester.pumpAndSettle();
      expect(
        find.text('This action is not available between this app and that server. Updating the app may help.'),
        findsOneWidget,
      );
      expect(repo.requests, isEmpty);
    },
  );
  testWidgets(
    'account messenger points to who can reach me here, and a private '
    'reply goes through the messenger to that person (#1823, #1824)',
    (tester) async {
      final repo = FakeAccountContactRepository()
        ..people.add({'id': 'person', 'name': 'Alice'});
      final messenger = FakeMessengerRepository();
      await showPortal(
        tester,
        const AccountMessengerScreen(),
        contacts: repo,
        messenger: messenger,
      );
      // #1823 — this server's opt-in became the audiences in Me; only a
      // linked server keeps a switch of its own.
      expect(find.byType(SwitchListTile), findsNothing);
      final more = find.byKey(const ValueKey('account-messenger-more'));
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('portal-visibility-link')), findsOneWidget);
      expect(find.byType(Switch), findsNothing, reason: 'nor in the menu that leads there');
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Alice');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MeEntry, 'Alice'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Hello from my account');
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(
        messenger
            .threads[FakeMessengerRepository.threadKey(
              MessageContextKind.account,
              'person',
            )]
            ?.single
            .body,
        'Hello from my account',
      );
      expect(find.text('Hello from my account'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('employment switch writes employment only', (tester) async {
    final repo = FakeAccountContactRepository();
    await showPortal(
      tester,
      const Scaffold(
        body: MemberEmploymentTile(member: 'admin', editable: true),
      ),
      contacts: repo,
    );
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(repo.employed['admin'], isTrue);
  });
  testWidgets('an employment with dates or an amount is not switched, and the switch says where it is changed',
      (tester) async {
    await showPortal(
      tester,
      const Scaffold(
        body: MemberEmploymentTile(member: 'admin', editable: true),
      ),
      contacts: _TermsKept(),
    );
    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('This employment has dates or an amount. Change it on the employment page.'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
  });
}

/// A business that keeps the terms of a member's employment: the switch is refused.
class _TermsKept extends FakeAccountContactRepository {
  @override
  Future<bool> employment(String member, {bool? employed}) => employed == null
      ? super.employment(member)
      : throw const PostgrestException(message: 'employment', code: DkCode.dko01, details: 'employment_page');
}

class _IncompatibleDirectory extends FakeDirectoryRepository {
  @override
  Future<SourceCardsPage> workspaces(
    DirectorySource source,
    String query, {
    int page = 0,
    String? kind,
    List<String> amenities = const [],
    List<String> accessibility = const [],
  }) async {
    final cards = await super.workspaces(source, query, page: page, kind: kind);
    return SourceCardsPage(cards.cards, incompatible: true, more: false);
  }
}
