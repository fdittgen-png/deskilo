// SPDX-License-Identifier: AGPL-3.0-or-later
// #2472: a new discussion starts from who I can write to. Before any search
// the messenger lists the people of each workspace I share with them, one
// collapsible section per workspace with its count, then my groups; typing
// suggests people and groups from the first letter, and a tap, or Enter on
// the highlighted suggestion, opens the conversation. Who is reachable is
// the server's answer (pgTAP 253); these tests own the screen's wiring.
import 'package:deskilo/core/demo/data/personal_message_directory_repository.dart';
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/core/ui/me_kit/me_entry.dart';
import 'package:deskilo/core/ui/me_kit/me_says.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/domain/personal_message_directory.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/directory/presentation/account_messenger_screen.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/presentation/widgets/people_without_account.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _field = ValueKey('account-messenger-portal-find-people-2');
const _suggestions = ValueKey('recipient-suggestions');

Future<void> _show(
  WidgetTester tester, {
  required FakeAccountContactRepository contacts,
  required FakeMessengerRepository messenger,
  Size size = const Size(800, 2000),
}) async {
  await pumpApp(
    tester,
    const AccountMessengerScreen(),
    size: size,
    overrides: standardTestOverrides(
      auth: FakeAuthRepository.signedIn(),
      contacts: contacts,
      messenger: messenger,
    ),
  );
  await tester.pumpAndSettle();
}

ReachablePerson _p(String ws, String id, String name) => ReachablePerson(
  workspaceId: ws,
  workspaceName: ws == 'w1' ? 'Atelier' : 'Loft',
  id: id,
  name: name,
);

FakeAccountContactRepository _contacts() => FakeAccountContactRepository()
  ..reachable.addAll([
    _p('w1', 'a', 'Alice Martin'),
    _p('w1', 'b', 'Bob Marchand'),
    _p('w1', 'user-1', 'Me Myself'),
    _p('w2', 'a', 'Alice Martin'),
    _p('w2', 'e', 'Élodie Rami'),
  ]);

FakeMessengerRepository _withGroup() => FakeMessengerRepository()
  ..inboxRows.add({
    'context_kind': 'account_group',
    'context_id': 'g1',
    'title': 'Floor crew',
    'last_body': '',
    'last_at': '2026-07-15T09:00:00Z',
    'unread': 0,
    'member_count': 3,
  });

Iterable<String> _suggested(WidgetTester tester) => tester
    .widgetList<MeEntry>(
      find.descendant(of: find.byKey(_suggestions), matching: find.byType(MeEntry)),
    )
    .map((t) => t.title);

/// What a server answers that lists a business once: Atelier by its live side, Halle by its test side alone.
class _TwoSides extends FakePersonalMessageDirectoryRepository {
  _TwoSides({required this.testSide}) : super(reachable: () => const []);

  /// Whether the server says the side at all.
  final bool testSide;

  @override
  Future<DirectoryPage<DirectoryWorkspace>> workspaces({String? after}) async => DirectoryPage(
    items: [
      for (final raw in [
        {'network_id': 'live', 'permitted_name': 'Atelier', if (testSide) 'environment': 'prod'},
        {'network_id': 'test', 'permitted_name': 'Halle', if (testSide) 'environment': 'dev'},
      ])
        DirectoryWorkspace.decode(JsonReader.of(raw, context: 'a listed business')),
    ],
    status: RelationshipStatus.ready,
  );

  @override
  Future<DirectoryPage<DirectoryPerson>> people(String networkId, {String? after, String query = ''}) async =>
      DirectoryPage(
        items: [DirectoryPerson(id: 'ada', workspaceRef: networkId, name: 'Ada Lovelace')],
        status: RelationshipStatus.ready,
      );
}

/// The orange mark of a test side.
final _testMark = find.byKey(const ValueKey('env-pill-dev'));

/// The open business with two people of the desk, two without an account and one of those who left.
FakeWorkspaceRepository _withoutAccounts() {
  Member person(String id, {String user = '', String first = '', MemberStatus status = MemberStatus.active}) => Member(
    id: id,
    workspaceId: 'ws-1',
    userId: user,
    isAdmin: false,
    isOwner: false,
    status: status,
    managedIdentity: PersonalInfo(firstName: first, lastName: 'Birk'),
  );
  final spaces = FakeWorkspaceRepository.withWorkspace()
    ..otherMembers.addAll([
      person('m-login', user: 'user-2'),
      person('m-ana', first: 'Ana'),
      person('m-ben', first: 'Ben'),
      person('m-gone', status: MemberStatus.exited),
    ])
    ..managedIdentities['m-ana'] = const PersonalInfo(email: 'ana+desk@customer.test')
    ..managedIdentities['m-ben'] = const PersonalInfo(email: 'ben@customer.test');
  return spaces;
}

/// The messenger over [workspace], where the open business has nobody else with an account.
Future<List<Uri>> _showPeople(WidgetTester tester, FakeWorkspaceRepository workspace, {double width = 390}) async {
  final opened = <Uri>[];
  await pumpApp(
    tester,
    const AccountMessengerScreen(),
    size: Size(width, 1600),
    overrides: [
      ...standardTestOverrides(
        auth: FakeAuthRepository.signedIn(),
        workspace: workspace,
        messenger: FakeMessengerRepository(),
        personalDirectory: FakePersonalMessageDirectoryRepository(
          reachable: () => [const ReachablePerson(workspaceId: 'ws-1', workspaceName: 'Atelier', id: 'a', name: 'Alice')],
        ),
      ),
      linkLauncherProvider.overrideWithValue((uri) async {
        opened.add(uri);
        return true;
      }),
    ],
  );
  await tester.pumpAndSettle();
  return opened;
}

/// The messenger over a server that lists a business once; [saysSide]: with the side it is on.
Future<void> _showSides(WidgetTester tester, {required bool saysSide, double width = 800}) async {
  await pumpApp(
    tester,
    const AccountMessengerScreen(),
    size: Size(width, 1600),
    overrides: standardTestOverrides(
      auth: FakeAuthRepository.signedIn(),
      messenger: FakeMessengerRepository(),
      personalDirectory: _TwoSides(testSide: saysSide),
    ),
  );
  await tester.pumpAndSettle();
}

/// Taps [what] and waits for what it opens.
Future<void> _press(WidgetTester tester, Finder what) async {
  await tester.tap(what);
  await tester.pumpAndSettle();
}

final _line = find.byKey(const ValueKey('without-account-line'));
final _invite = find.byKey(const ValueKey('without-account-invite'));
final _mail = find.byKey(const ValueKey('without-account-mail'));

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at ${width.toInt()} a business is one section, marked when only its test side is mine', (tester) async {
      await _showSides(tester, saysSide: true, width: width);
      expect(find.text('Atelier (1)'), findsOneWidget);
      expect(find.text('Halle (1)'), findsOneWidget);
      expect(_testMark, findsOneWidget);
      expect(
        find.descendant(of: find.widgetWithText(MeFold, 'Halle (1)'), matching: _testMark),
        findsOneWidget,
        reason: 'the live side carries no mark',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('at ${width.toInt()} it says how many have no account, beside its two buttons or over them', (tester) async {
      await _showPeople(tester, _withoutAccounts(), width: width);
      expect(find.text('2 people have no account and get no messages here.'), findsOneWidget);
      final beside = tester.getTopLeft(_invite).dy < tester.getBottomLeft(_line).dy;
      expect(beside, width >= 768);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a server that does not say the side is read as before', (tester) async {
    await _showSides(tester, saysSide: false);
    expect(find.text('Halle (1)'), findsOneWidget);
    expect(_testMark, findsNothing);
  });

  testWidgets('without the right to manage members nothing is said about people without an account', (tester) async {
    final spaces = _withoutAccounts();
    spaces.myMember = spaces.myMember.copyWith(isOwner: false, isAdmin: false);
    await _showPeople(tester, spaces);
    expect(find.text('Atelier (1)'), findsOneWidget);
    expect(_line, findsNothing);
    expect(_mail, findsNothing);
  });

  testWidgets('"Invite them" lists these people and opens the invitation of one', (tester) async {
    await _showPeople(tester, _withoutAccounts());
    await _press(tester, _invite);
    expect(find.byType(PeopleToInviteList), findsOneWidget);
    expect(find.byKey(const ValueKey('without-account-m-ana')), findsOneWidget);
    expect(find.text('Ben BIRK'), findsOneWidget);
    expect(find.byKey(const ValueKey('without-account-m-gone')), findsNothing);
    await _press(tester, find.text('Ben BIRK'));
    expect(find.byKey(const ValueKey('without-account-list')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('"Write an e-mail" hands the addresses to the mail program as blind copies', (tester) async {
    final opened = await _showPeople(tester, _withoutAccounts());
    await _press(tester, _mail);
    expect(opened.single.toString(), 'mailto:?bcc=ana%2Bdesk%40customer.test,ben%40customer.test');
  });

  testWidgets('without an address on file no mail program opens, and it is said', (tester) async {
    final spaces = _withoutAccounts()..managedIdentities.clear();
    final opened = await _showPeople(tester, spaces);
    await _press(tester, _mail);
    expect(opened, isEmpty);
    expect(find.text('None of these people has an e-mail address on file.'), findsOneWidget);
  });

  testWidgets('lists who I can write to by workspace, with counts, a person '
      'in two workspaces under both, never me, then my groups', (tester) async {
    await _show(tester, contacts: _contacts(), messenger: _withGroup());
    expect(find.byKey(const ValueKey('reachable-heading')), findsOneWidget);
    expect(find.text('Atelier (2)'), findsOneWidget);
    expect(find.text('Loft (2)'), findsOneWidget);
    expect(find.byKey(const ValueKey('reachable-person--w1-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('reachable-person--w2-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('reachable-person--w1-user-1')), findsNothing);
    expect(find.text('Groups (1)'), findsOneWidget);
    expect(find.byKey(const ValueKey('reachable-group-g1')), findsOneWidget);
    expect(find.text('AM'), findsNWidgets(2)); // initials, once per workspace

    // A section collapses.
    await tester.tap(find.text('Atelier (2)'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reachable-person--w1-b')), findsNothing);
    expect(find.byKey(const ValueKey('reachable-person--w2-a')), findsOneWidget);
  });

  testWidgets('one letter suggests, prefix before contains, accents ignored, '
      'a shared person once with both workspaces', (tester) async {
    await _show(tester, contacts: _contacts(), messenger: _withGroup());
    await tester.enterText(find.byKey(_field), 'm');
    await tester.pump();
    // "Me Myself" is me and never suggested; Martin / Marchand are last
    // names (prefix of a word), Élodie Rami only contains an m.
    expect(_suggested(tester), ['Alice Martin', 'Bob Marchand', 'Élodie Rami']);
    expect(
      find.descendant(of: find.byKey(_suggestions), matching: find.text('Atelier, Loft')),
      findsOneWidget,
    );

    await tester.enterText(find.byKey(_field), 'elo');
    await tester.pump();
    expect(_suggested(tester), ['Élodie Rami']);

    await tester.enterText(find.byKey(_field), 'fl');
    await tester.pump();
    expect(_suggested(tester), ['Floor crew']);
    expect(find.bySemanticsLabel(RegExp('Write to Floor crew')), findsOneWidget);
  });

  testWidgets('Down then Enter opens the highlighted person; Esc closes the '
      'list', (tester) async {
    final messenger = FakeMessengerRepository();
    await _show(tester, contacts: _contacts(), messenger: messenger);
    await tester.tap(find.byKey(_field));
    await tester.enterText(find.byKey(_field), 'mar');
    await tester.pump();
    expect(_suggested(tester), ['Alice Martin', 'Bob Marchand']);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byKey(_suggestions), findsNothing);

    await tester.enterText(find.byKey(_field), 'mar ');
    await tester.enterText(find.byKey(_field), 'mar');
    await tester.pump();
    expect(find.byKey(_suggestions), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Hi Bob');
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(
      messenger
          .threads[FakeMessengerRepository.threadKey(MessageContextKind.account, 'b')]
          ?.single
          .body,
      'Hi Bob',
    );
  });

  testWidgets('a tap on a suggested group opens the group thread', (tester) async {
    await _show(tester, contacts: _contacts(), messenger: _withGroup());
    await tester.enterText(find.byKey(_field), 'crew');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('recipient-suggestion-g::g1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('context-thread')), findsOneWidget);
  });

  testWidgets('with no reachable person the directory says how to find some', (
    tester,
  ) async {
    await _show(
      tester,
      contacts: FakeAccountContactRepository(),
      messenger: FakeMessengerRepository(),
    );
    expect(find.byKey(const ValueKey('reachable-empty-')), findsOneWidget);
    expect(find.byKey(const ValueKey('reachable-groups-heading')), findsNothing);
    await tester.enterText(find.byKey(_field), 'a');
    await tester.pump();
    expect(find.byKey(_suggestions), findsNothing);
  });

  testWidgets('a server that cannot answer offers a retry, which recovers', (
    tester,
  ) async {
    final contacts = _contacts()..failReachable = true;
    await _show(tester, contacts: contacts, messenger: FakeMessengerRepository());
    expect(find.byKey(const ValueKey('reachable-retry-')), findsOneWidget);
    contacts.failReachable = false;
    await tester.tap(find.byKey(const ValueKey('reachable-retry-')));
    await tester.pumpAndSettle();
    expect(find.text('Atelier (2)'), findsOneWidget);
  });

  testWidgets('fits 360 px with the suggestions open', (tester) async {
    final contacts = FakeAccountContactRepository()
      ..reachable.add(
        _p('w1', 'x', 'Maximilian Alexander von Hohenzollern-Sigmaringen'),
      );
    await _show(
      tester,
      contacts: contacts,
      messenger: _withGroup(),
      size: const Size(360, 800),
    );
    await tester.enterText(find.byKey(_field), 'max');
    await tester.pump();
    expect(find.byKey(_suggestions), findsOneWidget);
    expect(tester.takeException(), isNull);
    final row = find.byKey(const ValueKey('recipient-suggestion-p::x'));
    expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
  });
}
