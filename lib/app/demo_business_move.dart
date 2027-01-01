// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The move of a business in the Demo and in tests: a made-up new server that answers as itself, its line in the form, a yes that is
// kept as long as the visit, and no account to ask a second factor of.
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:meta/meta.dart';

import '../core/codes/dk_code.dart';
import '../core/links/demo_moved_business.dart';
import '../features/mcp/providers/business_move_providers.dart';
import '../features/workspace/domain/business_connections.dart';
import '../features/workspace/domain/business_move.dart';
import '../features/workspace/domain/business_move_people.dart';
import '../features/workspace/domain/business_partners.dart';
import '../features/workspace/providers/move_server_providers.dart' show moveServerProvider, selectedMoveServerProvider;

/// The line the made-up new server of the Demo gave out for the business [business].
@visibleForTesting
String demoPlaceLine(String business) =>
    '{"format": 1, "place": "7a1d5c60-3b2e-4f7a-9c18-52d0e6b4a901", "business": "$business", '
    '"server": "$demoNewServer", "address": "$demoNewServerAddress", '
    '"key": "sb_publishable_demo0new0server0only000", '
    '"name": "Nordlicht Server", "country": "DE", "hand_back": "${'0' * 64}"}';

/// The installation id of the made-up new server.
@visibleForTesting
const demoNewServer = 'c4b8e2f0-6d13-4a95-8e27-1f9a0b3c5d72';

/// Keeps the yes in memory. It never lets a business go: that is a step of the operator's tool.
@visibleForTesting
class FakeBusinessMoveRepository implements BusinessMoveRepository {
  FakeBusinessMoveRepository({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  /// How far the move is.
  BusinessMove current = BusinessMove.none;

  @override
  Future<BusinessMove> move(String workspaceId) async => current;

  /// Where the business is once it has moved; null while it is here.
  BusinessMoved? gone;

  /// What reading where it is fails with; null when it is read.
  Exception? unread;

  @override
  Future<BusinessMoved?> moved(String workspaceId) async => unread == null ? gone : throw unread!;

  /// The own code of the person, or what asking for it is refused with; and how often it was asked for.
  String ownCode = '7f3a09c25be148d6a1902c4be87d53f0';
  Exception? noCode;
  int codesRead = 0;

  @override
  Future<String> code(String workspaceId) async {
    codesRead++;
    return noCode == null ? ownCode : throw noCode!;
  }

  /// What the new server says to each code, and what it was asked. Every other code is a wrong one.
  Map<String, MoveAnswer> answers = {};
  final List<String> confirmed = [];

  @override
  Future<MoveAnswer> confirm(String code) async {
    confirmed.add(code);
    return answers[code] ?? const MoveRefused(DkCode.dkr28, '{"reason": "unknown"}');
  }

  /// Who has come: the owner, one with their code, one without, whom the owner can still send away, and two who have not: for one of them
  /// a code of the owner waits.
  List<MovedPerson>? come = [
    MovedPerson(memberId: 'demo-moved-1', name: 'Camille Laurent', arrival: MoveArrival.code, cameAt: DateTime.utc(2026, 11, 3, 9)),
    MovedPerson(memberId: 'demo-moved-2', name: 'Jonas Weber', arrival: MoveArrival.withoutCode, cameAt: DateTime.utc(2026, 11, 4, 9), room: MoveRoom.live,
        somebodyElse: true, endUntil: DateTime.utc(2026, 12, 4, 9)),
    const MovedPerson(memberId: 'demo-moved-3', name: 'Marta Ruiz', arrival: MoveArrival.waiting),
    MovedPerson(memberId: 'demo-moved-5', name: 'Nadia Benali', arrival: MoveArrival.waiting, rights: true, codeUntil: DateTime.utc(2026, 11, 11, 9)),
    MovedPerson(memberId: 'demo-moved-4', name: 'Olga Owner', arrival: MoveArrival.you, cameAt: DateTime.utc(2026, 11, 2, 9)),
  ];

  @override
  Future<MovedPeople?> people(String workspaceId) async => come == null ? null : MovedPeople(come!, ended: ended);

  /// What is connected again: two wait, one is there, and one payment arrived late.
  BusinessConnections connected = BusinessConnections(
    arrived: true,
    connections: const [
      BusinessConnection(kind: ConnectionKind.payments, name: 'stripe', had: 1, now: 1),
      BusinessConnection(kind: ConnectionKind.einvoices, had: 1, now: 0),
      BusinessConnection(kind: ConnectionKind.boards, had: 2, now: 1),
    ],
    late: [
      LatePayment(provider: 'stripe', number: 'cs_demo_a1b2c3', kind: LateKind.payment, day: DateTime.utc(2026, 11, 3), byItself: true),
    ],
  );

  @override
  Future<BusinessConnections> connections(String workspaceId) async => connected;

  /// The partners: one agreed again, one was told, one has to be told by a person. They are the ones the Demo is connected with; their
  /// ids stand as text, because this file is in the first download and the Demo's data is not.
  BusinessPartners told = BusinessPartners(
    left: false,
    partners: [
      const BusinessPartner(
        linkId: 'demo-agreed',
        partyId: 'demo-supplier-coffee',
        supplier: true,
        name: 'Torréfaction du Port',
        news: PartnerNews.agreed,
      ),
      BusinessPartner(
        linkId: 'demo-told',
        partyId: 'demo-customer-lumi',
        supplier: false,
        name: 'Atelier Lumi',
        news: PartnerNews.told,
        toldAt: DateTime.utc(2026, 11, 2),
      ),
      const BusinessPartner(
        linkId: 'demo-silent',
        partyId: 'demo-supplier-cleaning',
        supplier: true,
        name: 'Propre & Net',
        news: PartnerNews.notReached,
      ),
    ],
  );

  @override
  Future<BusinessPartners> partners(String workspaceId) async => told;

  /// The memberships the owner ended.
  List<EndedMembership> ended = [];

  /// The records the owner made a code for, and what the next step of the owner is refused with.
  final List<String> codesMade = [];
  Exception? ownerRefused;

  @override
  Future<OwnerCode> ownerCode(String workspaceId, String memberId) async {
    if (ownerRefused case final refused?) throw refused;
    codesMade.add(memberId);
    final until = DateTime.utc(2026, 11, 12, 9);
    _change(memberId, (p) => MovedPerson(memberId: p.memberId, name: p.name, arrival: p.arrival, rights: p.rights, codeUntil: until));
    return OwnerCode('c41d7e90ab3358f26d0b9e17f5a2c864', until);
  }

  @override
  Future<void> endMembership(String workspaceId, String memberId, String reason) async {
    if (ownerRefused case final refused?) throw refused;
    ended = [EndedMembership(name: come!.firstWhere((p) => p.memberId == memberId).name, endedAt: DateTime.utc(2026, 11, 5, 9), reason: reason), ...ended];
    _change(memberId, (p) => MovedPerson(memberId: p.memberId, name: p.name, arrival: MoveArrival.waiting, rights: p.rights));
  }

  /// Puts what [next] makes of the person with the record [memberId] in their place.
  void _change(String memberId, MovedPerson Function(MovedPerson person) next) =>
      come = come!.map((p) => p.memberId == memberId ? next(p) : p).toList();

  /// The businesses that ended a membership of the person who is signed in.
  List<String> endedFor = [];

  @override
  Future<List<String>> endedAccess() async => endedFor;

  @override
  Future<void> agree(String workspaceId, NewServerPlace place) async {
    current = BusinessMove(agreedAt: _now(), name: place.name, address: place.address, country: place.country);
  }
}

/// The move of a business in the Demo, agreed to at the Demo's own time [now].
List<Override> demoMoveOverrides(DateTime Function() now) => [
  businessMoveRepositoryProvider.overrideWithValue(FakeBusinessMoveRepository(now: now)),
  oneMoveServer(),
  installationAtProvider.overrideWithValue((_) async => demoNewServer),
  // the businesses of the Demo have names for numbers, which no server would take: the line carries an invented one
  offeredPlaceLineProvider.overrideWithValue((_) => demoPlaceLine('0d9c7a44-2b63-4e19-8c5d-6a7e21b3f402')),
  moveAsksSecondFactorProvider.overrideWithValue(false),
];

/// The Demo and most tests have one server: whichever number is named, it is the one that answers.
@visibleForTesting
Override oneMoveServer() => moveServerProvider.overrideWith((ref, _) async => ref.watch(selectedMoveServerProvider));
