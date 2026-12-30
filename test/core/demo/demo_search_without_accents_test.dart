// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo finds a name with or without its accents in the five places where the server does: Discover, the message
// directory, the people to invite to a meeting, the accounts and the clients of a teacher. A percent sign, an underscore and
// a backslash are letters there too.
import 'package:deskilo/core/demo/data/demo_me_meetings.dart';
import 'package:deskilo/core/demo/data/personal_message_directory_repository.dart';
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/features/directory/domain/discovery_paging.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_clients.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:flutter_test/flutter_test.dart';

/// No appointment is asked for here.
class _NoTimes extends Fake implements AppointmentPort {}

void main() {
  test('Discover: by the name, the address and a service', () async {
    final directory = FakeDirectoryRepository()
      ..cards.addAll([
        PublicWorkspace('a', 'https://a.example', 'key', {
          'name': 'Pézenas Coworking',
          'address': '1 allée des Érables',
          'services': [
            {
              'name': 'Café à 50%',
              'category': 'Pâtisserie',
              'price_minor': 300,
              'currency': 'EUR',
              'tax_treatment': PublicTaxTreatment.values.first.name,
            },
          ],
        }),
        const PublicWorkspace('b', 'https://a.example', 'key', {'name': 'Le Moulin'}),
      ]);
    Future<String> found(String typed) async {
      final page = await directory.workspaces(const DirectorySource('https://a.example', 'key'), typed);
      return page.cards.map((c) => c.id).join(',');
    }

    expect(await found('pezenas'), 'a');
    expect(await found('Pézenas'), 'a');
    expect(await found('erables'), 'a');
    expect(await found('patisserie'), 'a');
    expect(await found('0%'), 'a');
    expect(await found('p%s'), '');
    expect(await found(' '), 'a,b');
  });

  test('the message directory', () async {
    final directory = FakePersonalMessageDirectoryRepository(
      reachable: () => const [
        ReachablePerson(workspaceId: 'w', workspaceName: 'Loft', id: '1', name: 'Jürgen Müller'),
        ReachablePerson(workspaceId: 'w', workspaceName: 'Loft', id: '2', name: 'Emma Weiß'),
      ],
    );
    Future<String> found(String typed) async =>
        (await directory.people('w', query: typed)).items.map((p) => p.id).join(',');
    expect(await found('muller'), '1');
    expect(await found('Müller'), '1');
    expect(await found('WEISS'), '2');
    expect(await found('m_ller'), '');
  });

  test('the people to invite to a meeting', () async {
    final meetings = DemoMeMeetings(DemoFixture.build());
    final all = await meetings.invitable('');
    final first = all.first;
    // the Demo's people are written without accents: typed with one, they are found all the same
    final typed = first.name.toUpperCase().replaceAll('A', 'Á').replaceAll('E', 'É');
    expect(typed, isNot(first.name.toUpperCase()));
    final alike = all.where((p) => p.name == first.name).map((p) => p.id);
    expect((await meetings.invitable(' $typed ')).map((p) => p.id), alike);
    expect((await meetings.invitable(first.name)).map((p) => p.id), alike);
    expect(await meetings.invitable('%'), isEmpty);
  });

  test('the accounts, of two letters or more', () async {
    final accounts = FakeAccountContactRepository()
      ..people.addAll([
        {'id': '1', 'name': 'Élodie Petit'},
      ]);
    expect(await accounts.search('elodie'), hasLength(1));
    expect(await accounts.search('Élodie'), hasLength(1));
    expect(await accounts.search('é'), isEmpty);
    expect(await accounts.search('%p'), isEmpty);
  });

  test('the clients of a teacher, of two letters or more', () async {
    final clients = InMemorySessionClients(
      _NoTimes(),
      returning: const [SessionClient(memberId: '1', name: 'Jürgen Weiß')],
    );
    expect(await clients.find('w', 'jurgen weiss'), hasLength(1));
    expect(await clients.find('w', 'Jürgen Weiß'), hasLength(1));
    expect(await clients.find('w', 'ß'), isEmpty, reason: 'one letter typed is too short, as on the server');
  });
}
