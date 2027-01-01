// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A visit to the made-up businesses: nobody is signed in, and each call says at which business the visitor looks and with whose eyes.
// Pure.
import 'dart:convert';

import 'package:meta/meta.dart';

import '../../trace/trace_logger.dart';
import 'look_scenario.dart';

/// The header by which a call says that it is a visitor's.
const lookHeader = 'x-deskilo-look';

/// What the header says at the door: the page of the scenarios and the beginning of a visit.
const lookDoor = 'door';

/// Why a visit went no further.
enum LookEnd {
  /// Its time is over.
  over,

  /// The operator took the business away.
  closed,
}

/// Where a visit was begun, and where leaving it leads back to.
enum LookFrom {
  /// The public page of the scenarios.
  page,

  /// The places of somebody who is signed in, among which the examples stand.
  places;

  /// What a tab kept as [wire]; the public page for anything else.
  static LookFrom of(Object? wire) => values.where((f) => f.name == wire).firstOrNull ?? page;
}

/// Where a visitor stands: a business of a scenario, and whose sight they have.
@immutable
class LookVisit {
  const LookVisit({
    required this.id,
    required this.endsAt,
    required this.scenario,
    required this.business,
    required this.sight,
    this.from = LookFrom.page,
    this.ended,
    this.fromReload = false,
  });

  final String id;
  final DateTime endsAt;
  final LookScenario scenario;
  final LookBusiness business;
  final LookSight sight;
  final LookFrom from;

  /// Why the visit goes no further; null while it goes on. One that ended stays until the visitor leaves it or begins again: its pages
  /// have the addresses of the app's own, and without it a reload would show the person's own business there.
  final LookEnd? ended;

  /// Whether the visit was going on before the page was loaded, so that the browser's address is one of its pages.
  final bool fromReload;

  /// The made-up person whose sight the visitor has.
  String get person => business.sights[sight]!;

  /// What the header of each call says.
  String get header => '${business.id}/${sight.name}/$id';

  /// The same visit at [business], with the sight the visitor has where the business offers it.
  LookVisit at(LookBusiness business, {LookSight? sight}) => LookVisit(
    id: id,
    endsAt: endsAt,
    scenario: scenario,
    business: business,
    sight: business.sights.containsKey(sight ?? this.sight) ? sight ?? this.sight : business.sights.keys.first,
    from: from,
  );

  /// The same visit, which goes no further because of [why].
  LookVisit endedBy(LookEnd why) =>
      LookVisit(id: id, endsAt: endsAt, scenario: scenario, business: business, sight: sight, from: from, ended: why);

  /// The visit as the browser tab keeps it over a reload.
  String toTab() => jsonEncode({
    'visit': id,
    'ends_at': endsAt.toIso8601String(),
    'business': business.id,
    'sight': sight.name,
    'from': from.name,
    'ended': ?ended?.name,
    'scenario': scenario.raw,
  });

  /// The visit a tab kept in [text], ended where its time is over at [now]; null when it cannot be read.
  static LookVisit? fromTab(String? text, DateTime now) {
    if (text == null) return null;
    try {
      final kept = jsonDecode(text) as Map<String, Object?>;
      final endsAt = DateTime.parse(kept['ends_at']! as String);
      final scenario = LookScenario.fromJson(kept['scenario']);
      final business = scenario.businesses.firstWhere((b) => b.id == kept['business']);
      final sight = LookSight.of(kept['sight'] as String?);
      if (sight == null || !business.sights.containsKey(sight)) return null;
      return LookVisit(
        id: kept['visit']! as String,
        endsAt: endsAt,
        scenario: scenario,
        business: business,
        sight: sight,
        from: LookFrom.of(kept['from']),
        ended: LookEnd.values.where((end) => end.name == kept['ended']).firstOrNull ?? (endsAt.isAfter(now) ? null : LookEnd.over),
        fromReload: true,
      );
    } on Object catch (e, st) {
      // what an older app or another hand left in the tab is no visit, and the page of the scenarios opens
      TraceLogger.instance.log(TraceLevel.debug, 'look', 'the kept visit was not read', error: e, stackTrace: st);
      return null;
    }
  }
}
