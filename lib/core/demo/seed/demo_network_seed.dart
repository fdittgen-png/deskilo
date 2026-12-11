// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2327 — the processes that reach beyond the space's own walls: the
// public directory it is listed in, the visits its people pay to other
// spaces as guests, and the message requests that arrive from people
// outside the ones a member chose to be reachable by.
//
// The other spaces are invented and live only here; the people are the
// cast. Every instant with an hour goes through [demoAt], the space's
// own clock.
//
// #2405 — every listed space lives on the demo's own server
// ([kDemoServerOrigin]), so a visitor can follow a space from the map to
// its page, its conditions and a request, and each step is answered from
// the fixture: asking to join lands in the in-memory directory, writing
// to the hosts opens an inquiry in the in-memory messenger, and the hosts
// who would read it are invented. Nothing reaches a real space.
import 'dart:async';

import '../../../features/directory/domain/messenger.dart';
import '../../../features/directory/domain/public_workspace.dart';
import '../../../features/visits/domain/guest_participation.dart';
import '../../../features/workspace/domain/bi_query.dart';
import '../../../features/workspace/domain/bi_report_definition.dart';
import '../../../features/workspace/domain/bi_saved_view.dart';
import '../../time/calendar_days.dart';
import '../data/connected_installations.dart';
import '../data/guest_participation_repository.dart';
import '../data/messenger_repository.dart';
import '../data/public_directory_repository.dart';
import '../demo_clock.dart';
import '../demo_dataset.dart';
import '../demo_persona.dart';
import '../demo_space_ids.dart';
import 'demo_people_seed.dart';
import 'demo_practice_seed.dart';
import 'demo_second_space_seed.dart';

/// The second space: a whole public page, from its presentation to its
/// conditions and the hosts who answer (#2405).
const _demoNeighbourQuai = PublicWorkspace('demo-quai', kDemoServerOrigin, '', {
  'name': 'Le Quai Numérique',
  'amenities': ['wifi', 'meeting_room', 'parking'],
  'accessibility': ['step_free_entrance', 'accessible_toilet'],
  'opening_hours': {'weekdays': [1, 2, 3, 4, 5], 'start_minutes': 510,
    'end_minutes': 1140, 'timezone': 'Europe/Paris'},
  'kinds': ['coworking'],
  'address': '9 quai des Pêcheurs\n34200 Sète',
  'host_type': 'company',
  'description':
      'Twelve desks on the harbour, a meeting room and a terrace. '
      'Members come every day; guests are welcome for a day or two.',
  'plans':
      'Open Monday to Friday, 8:30–19:00. Day pass €18, a carnet of '
      'ten days €150, monthly membership €190. A first half-day visit '
      'is free: write to the hosts to arrange it.',
  'email': 'hello@quai-numerique.example.test',
  'website': 'https://quai-numerique.example.test',
  'latitude': '43.4028',
  'longitude': '3.6966',
  'contacts': [
    {'name': 'Inès Caradec', 'owner': true},
    {'name': 'Malo Ferrand', 'owner': false},
  ],
});

/// Its hosts, as the inquiry sheet names them before anything is written.
const _demoQuaiHosts = [
  HostRosterEntry(name: 'Inès Caradec', role: 'owner'),
  HostRosterEntry(name: 'Malo Ferrand', role: 'admin'),
];

/// A third space, so the map has a region rather than a pair of pins.
/// #3554 — it takes no inquiries (a workshop by appointment): its page
/// offers to join, and its e-mail to copy, never a message nobody reads.
const _demoNeighbourHalles = PublicWorkspace(
  'demo-halles',
  kDemoServerOrigin,
  '',
  {
    'name': 'La Fabrique des Halles',
    'kinds': ['coworking'],
    'address': '2 rue des Halles\n34500 Béziers',
    'host_type': 'association',
    'description': 'A members’ association: a workshop, desks and a kitchen.',
    'plans': 'Membership €25 a year, then €10 a day. Workshop by appointment.',
    'email': 'contact@fabrique-halles.example.test',
    'takes_inquiries': false,
    'latitude': '43.3442',
    'longitude': '3.2158',
    'contacts': [
      {'name': 'Yann Le Berre', 'owner': true},
    ],
  },
);

const _demoSpaceDescription =
    'Six desks and a meeting room above the market '
    'square. Day passes, carnets and monthly memberships.';
// The carnets are the ones the space sells (`seedDemoCarnets`); the
// monthly fees rise every January of the history, so none is quoted.
const _demoSpacePlans =
    'Carnets of 10 half-days (€150) or 20 half-days (€280). Monthly '
    'memberships, half-time or full-time. Day passes on request.';

/// The demo space's own card: the owner finds their page in the same
/// directory a stranger searches, and opening it offers to enter.
PublicWorkspace _demoOwnCard() => PublicWorkspace('ws-1', kDemoServerOrigin, '', {
  'name': demoSpaceName,
  'address': demoSpaceAddress,
  'host_type': 'company',
  'description': _demoSpaceDescription,
  'plans': _demoSpacePlans,
  'email': 'bonjour@atelier-du-marche.example.test',
  'website': 'https://atelier-du-marche.example.test',
  'latitude': '43.4590',
  'longitude': '3.4230',
  'contacts': [
    {'name': demoCast[0].name, 'owner': true},
    {'name': demoCast[2].name, 'owner': false},
  ],
});

/// #3553 — a house in another country and currency beside the Demo space:
/// its prices stay in francs with their own tax word, never converted.
const _demoNeighbourZurich = PublicWorkspace('demo-zurich', kDemoServerOrigin, '', {
  'name': 'Limmat Cowork Zurich',
  'address': 'Beispielstrasse 12\n8005 Zurich',
  'host_type': 'company',
  'currency': 'CHF',
  'kinds': ['coworking'],
  'services': [
    {
      'name': 'Hot desk day',
      'category': 'Desks',
      'price_minor': 4500,
      'currency': 'CHF',
      'tax_treatment': 'included',
      // #2833 -- every term stated: it compares with another day desk in francs
      'unit': 'day',
      'resource': 'desk',
      'party_size': 1,
      'eligibility': 'anyone',
      'fees_minor': 0,
    },
    {
      'name': 'Meeting room',
      'category': 'Rooms',
      'duration_minutes': 60,
      'price_minor': 3500,
      'currency': 'CHF',
      'tax_treatment': 'included',
    },
  ],
  'takes_inquiries': true,
  'latitude': '47.3890',
  'longitude': '8.5170',
  'contacts': [
    {'name': 'Lea Brunner', 'owner': true},
  ],
});

/// #3554 — a practice near the Demo space, so Discover's kind chips and its
/// search over services have a practice to find: four public services (a
/// card names three), in euros, under the franchise that adds no VAT.
const _demoNeighbourPractice = PublicWorkspace(
  'demo-practice-garrigue',
  kDemoServerOrigin,
  '',
  {
    'name': 'Cabinet Garrigue',
    'address': '8 rue Conti\n34120 Pézenas',
    'host_type': 'company',
    'currency': 'EUR',
    'kinds': ['practice'],
    'services': [
      {
        'name': 'Relaxing massage',
        'category': 'Massages',
        'duration_minutes': 60,
        'price_minor': 6500,
        'currency': 'EUR',
        'tax_treatment': 'none',
      },
      {
        'name': 'Back massage',
        'category': 'Massages',
        'duration_minutes': 30,
        'price_minor': 3800,
        'currency': 'EUR',
        'tax_treatment': 'none',
      },
      {
        'name': 'Foot reflexology',
        'category': 'Reflexology',
        'duration_minutes': 45,
        'price_minor': 5000,
        'currency': 'EUR',
        'tax_treatment': 'none',
      },
      {
        'name': 'Five massages',
        'category': 'Packages',
        'price_minor': 29000,
        'currency': 'EUR',
        'tax_treatment': 'none',
      },
    ],
    'takes_inquiries': true,
    'latitude': '43.4594',
    'longitude': '3.4248',
    'contacts': [
      {'name': 'Inès Garrigue', 'owner': true},
    ],
  },
);

/// The space's own public page, published, and the directory that lists
/// it with its neighbours.
void seedDemoDirectory(FakeDirectoryRepository directory) {
  final practice = _demoPracticeCard();
  directory
    ..ownName = demoSpaceName
    ..local['address'] = demoSpaceAddress
    ..pages['ws-1'] = {
      'published': true,
      'document': <String, dynamic>{
        'description': _demoSpaceDescription,
        'amenities': ['wifi', 'meeting_room', 'kitchen', 'bike_parking'],
        'accessibility': ['lift'],
        'plans': _demoSpacePlans,
        'email': 'bonjour@atelier-du-marche.example.test',
        'website': 'https://atelier-du-marche.example.test',
      },
    }
    ..pages[practice.id] = {'published': true, 'document': practice.document}
    ..cards.addAll([
      _demoOwnCard(),
      _demoNeighbourQuai,
      _demoNeighbourHalles,
      _demoNeighbourZurich,
      _demoNeighbourPractice,
      practice,
    ]);
}

/// The owner-accessible practice is published under its own workspace id.
PublicWorkspace _demoPracticeCard() {
  final practice = demoPracticeSpace();
  return PublicWorkspace(practice.id, kDemoServerOrigin, '', {
    'name': practice.name,
    'address': practice.address,
    'host_type': 'company',
    'currency': practice.currencyCode,
    'contacts': [
      {'name': demoCast.first.name, 'owner': true},
    ],
  });
}

/// Two visits as a guest, in spaces the directory lists: one the host
/// confirmed, one still waiting for an answer.
FakeGuestParticipationRepository demoGuestVisits(DateTime now) {
  final today = demoDateOf(now);
  DateTime at(int days, int hour) {
    final d = today.add(Duration(days: days));
    return demoAt(d.year, d.month, d.day, hour);
  }

  return FakeGuestParticipationRepository(
    visits: [
      GuestParticipation(
        id: 'demo-visit-quai',
        workspaceId: _demoNeighbourQuai.id,
        workspaceName: _demoNeighbourQuai.name,
        status: GuestVisitStatus.confirmed,
        startsAt: at(6, 9),
        endsAt: at(6, 17),
        message: 'A day by the harbour, to meet a client in Sète.',
        requestedAt: at(-4, 11),
        decidedAt: at(-3, 9),
      ),
      GuestParticipation(
        id: 'demo-visit-halles',
        workspaceId: _demoNeighbourHalles.id,
        workspaceName: _demoNeighbourHalles.name,
        status: GuestVisitStatus.requested,
        startsAt: at(13, 14),
        endsAt: at(13, 18),
        message: 'May I try the workshop for an afternoon?',
        requestedAt: at(-1, 16),
      ),
    ],
  );
}

/// The messenger of this server: one message request, from the
/// applicant the space has not admitted yet; the hosts of every listed
/// space (#2405); and a visit request a stranger sent to this space's
/// hosts, which only the owner and the administrator see.
///
/// [actingMember] is the member the session currently looks through, so
/// the inbox answers per person as the server's `my_inbox` does.
FakeMessengerRepository demoMessenger(
  DateTime now, {
  String Function()? actingMember,
  String Function()? actingName,
}) {
  final yesterday = addCalendarDays(demoDateOf(now), -1);
  final asked = demoAt(yesterday.year, yesterday.month, yesterday.day, 18);
  const visitor = 'Noémie Garnier';
  const visitBody =
      'Hello! I work from Montpellier and will be in Pézenas next week. '
      'Could I try a desk for a day on Thursday before deciding on a carnet?';
  final hosts = {
    DemoPersona.owner.memberId,
    DemoPersona.admin.memberId,
  };
  return FakeMessengerRepository(now: now, actingName: actingName)
    ..requests.add(
      const MessageRequest(
        conversationId: 'demo-request-dov',
        userId: 'user-4',
        name: 'Dov Meir',
        body:
            'Hello! I applied to join a few weeks ago. Could I come by on '
            'Thursday to see the desks before you decide?',
      ),
    )
    ..roster['ws-1'] = [
      HostRosterEntry(name: demoCast[0].name, role: 'owner'),
      HostRosterEntry(name: demoCast[2].name, role: 'admin'),
    ]
    ..roster[demoPracticeSpaceId] = [
      HostRosterEntry(name: demoCast.first.name, role: 'owner'),
    ]
    ..roster[_demoNeighbourQuai.id] = _demoQuaiHosts
    ..spaceNames.addAll({
      'ws-1': demoSpaceName,
      _demoNeighbourQuai.id: _demoNeighbourQuai.name,
      _demoNeighbourPractice.id: _demoNeighbourPractice.name,
    })
    // #4845 -- the guide's promise: write to the hosts, and the demo answers.
    ..inquiryAnswers[_demoNeighbourQuai.id] = (
      host: _demoQuaiHosts.first.name,
      body:
          'Hello, and thank you for writing! A desk is free whenever you '
          'like: come by at 9:00 and ask for Inès.',
    )
    ..seesRequests = (actingMember == null ? null : () => hosts.contains(actingMember()))
    // #3554 — La Fabrique des Halles takes no inquiries: nobody is listed
    // (0760). Cabinet Garrigue's owner answers hers.
    ..roster[_demoNeighbourPractice.id] = const [
      HostRosterEntry(name: 'Inès Garrigue', role: 'owner'),
    ]
    ..inboxRows.add({
      'context_kind': MessageContextKind.inquiryIn.wire,
      'context_id': 'demo-inquiry-visit',
      'workspace_id': 'ws-1',
      'workspace_name': demoSpaceName,
      'title': visitor,
      'last_body': visitBody,
      'last_at': asked.toUtc().toIso8601String(),
      'unread': 1,
    })
    ..threads[FakeMessengerRepository.threadKey(
      MessageContextKind.inquiryIn,
      'demo-inquiry-visit',
    )] = [
      ContextMessage(
        id: 'demo-inquiry-visit-1',
        kind: MessageKind.inquiryMessage,
        body: visitBody,
        mine: false,
        authorName: visitor,
        createdAt: asked,
      ),
    ]
    // Ada's unread conversations in each of her spaces, as Me lists them:
    // each space's card on Me › Home counts its own.
    ..inboxRows.addAll([
      _spaceRow(
        ('ws-1', demoSpaceName),
        'demo-conv-bruno',
        demoCast[1].name,
        'Thank you! I will bring the coffee.',
        now.subtract(const Duration(hours: 2)),
      ),
      _spaceRow(
        (demoSecondSpaceId, demoSecondSpaceName),
        'de-conv-jonas',
        'Jonas Becker',
        'Willkommen zurück! Dein Schlüssel liegt am Empfang.',
        now.subtract(const Duration(hours: 1)),
      ),
    ])
    ..inboxVisible = actingMember == null
        ? null
        : (row) =>
              (row['context_kind'] != MessageContextKind.inquiryIn.wire ||
                  hosts.contains(actingMember())) &&
              (row[_forMember] == null || row[_forMember] == actingMember());
}

/// The demo's own key on an inbox row: whose inbox it is in (the server
/// answers `my_inbox` per person; the demo has one list for every persona).
const _forMember = 'demo_for_member';

Map<String, Object?> _spaceRow(
  (String, String) space,
  String conversationId,
  String title,
  String body,
  DateTime at,
) => {
  'context_kind': MessageContextKind.space.wire,
  'context_id': conversationId,
  'workspace_id': space.$1,
  'workspace_name': space.$2,
  'title': title,
  'last_body': body,
  'last_at': at.toUtc().toIso8601String(),
  'unread': 1,
  _forMember: DemoPersona.owner.memberId,
};

/// Two analyses the team saved on the business-analytics page. Neither
/// is the default, so a bare page still opens on the standard view.
InMemoryBiViewRepository demoBiViews() {
  final views = InMemoryBiViewRepository();
  // The in-memory save has no await: the view is stored before it returns.
  for (final (name, definition) in [
    (
      'Finance against last year',
      const BiViewDefinition(
        query: {'cmp': 'year'},
        cards: ['finance.invoiced', 'finance.collected'],
      ),
    ),
    (
      'Quarter by quarter',
      const BiViewDefinition(query: {'grain': 'quarter', 'cmp': 'previous'}),
    ),
    ('Occupancy and billing', BiViewDefinition.ofReport(_demoReport())),
  ]) {
    unawaited(
      views.save(
        'ws-1',
        scope: BiViewScope.workspace,
        name: name,
        definition: definition,
        expectedRevision: 0,
      ),
    );
  }
  return views;
}

/// A report of two pages: the occupancy figure beside it by floor, then the
/// month's invoicing as a table.
BiReportDefinition _demoReport() => BiReportDefinition(
  period: const BiReportPeriod.relative(BiGrain.month, 0),
  pages: [
    BiReportPage(
      id: 'p1',
      title: 'Occupancy',
      visuals: [
        BiReportVisual.kpi(
          id: 'v1',
          metricId: 'capacity.seat_utilisation',
          layout: const BiVisualLayout(order: 0, span: 3, height: 1),
        ),
        BiReportVisual.kpi(
          id: 'v2',
          metricId: 'capacity.seat_utilisation',
          layout: const BiVisualLayout(order: 1, height: 3),
        ).copyWith(type: BiVisualType.bar).withDimension('level'),
      ],
    ),
    BiReportPage(
      id: 'p2',
      title: 'Billing',
      visuals: [
        BiReportVisual.kpi(
          id: 'v3',
          metricId: 'finance.invoiced',
          layout: const BiVisualLayout(order: 0, height: 3),
        ).copyWith(type: BiVisualType.table),
      ],
    ),
  ],
);
