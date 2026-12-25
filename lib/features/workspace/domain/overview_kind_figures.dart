// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which figures a kind of business reads first on its Overview. One table: each row names more than the Overview shows,
// in order, so that the next one moves up when a function is off, a right is missing or a figure has no answer.
//
// Pure Dart.
library;

import 'package:meta/meta.dart';

import 'bi_modules.dart';
import 'known_business_kind.dart';
import 'kpi_overview.dart';

/// How many figures stand first.
const overviewFirstCount = 4;

const _invoiced = 'finance.invoiced';
const _placesUsed = 'capacity.seat_utilisation';
const _awaitingDecision = 'operations.pending_actions_current';

/// A practice and a salon both live from appointments.
const _byAppointment = [
  appointmentsAheadKpiId,
  openReceivablesKpiId,
  _invoiced,
  openPayablesKpiId,
  counterTodayKpiId,
  passesEndingKpiId,
  classPlacesKpiId,
  stockBelowMinimumKpiId,
  activeMembershipsKpiId,
];

/// Who works on orders: a freelancer and a service business.
const _byOrder = [
  _invoiced,
  openReceivablesKpiId,
  openQuotesKpiId,
  openPayablesKpiId,
  appointmentsAheadKpiId,
  counterTodayKpiId,
  stockBelowMinimumKpiId,
];

/// The figures of each kind, the most telling first.
@visibleForTesting
const overviewKindFigures = <KnownBusinessKind, List<String>>{
  KnownBusinessKind.coworking: [
    _placesUsed,
    activeMembershipsKpiId,
    _invoiced,
    openReceivablesKpiId,
    openPayablesKpiId,
    classPlacesKpiId,
    counterTodayKpiId,
    openQuotesKpiId,
  ],
  KnownBusinessKind.studio: [
    classPlacesKpiId,
    passesEndingKpiId,
    _invoiced,
    openReceivablesKpiId,
    activeMembershipsKpiId,
    openPayablesKpiId,
    appointmentsAheadKpiId,
    counterTodayKpiId,
  ],
  KnownBusinessKind.practice: _byAppointment,
  KnownBusinessKind.salon: _byAppointment,
  KnownBusinessKind.freelancer: _byOrder,
  KnownBusinessKind.shop: [
    counterTodayKpiId,
    stockBelowMinimumKpiId,
    openPayablesKpiId,
    openReceivablesKpiId,
    _invoiced,
    openQuotesKpiId,
    activeMembershipsKpiId,
  ],
  KnownBusinessKind.service: _byOrder,
  KnownBusinessKind.association: [
    activeMembershipsKpiId,
    openReceivablesKpiId,
    _awaitingDecision,
    openPayablesKpiId,
    _invoiced,
    classPlacesKpiId,
    counterTodayKpiId,
  ],
};

/// The modules of [modules] the kind [code] reads first, in its order. A business that chose no kind, and one of a kind
/// this app does not know yet, reads the row of a coworking space.
List<BiModule> overviewCandidates(String? code, List<BiModule> modules) => [
  for (final id in overviewKindFigures[KnownBusinessKind.fromCode(code) ?? KnownBusinessKind.coworking]!)
    ?modules.where((m) => m.id == id).firstOrNull,
];

/// What is known of a figure while the first ones are chosen.
enum FigureStand {
  /// Its read is on its way.
  reading,

  /// It has an answer, or its read failed and can be tried again: it holds its place.
  stands,

  /// It has no answer: the next figure moves up, and this one is among the others with its reason.
  noAnswer,

  /// The server is from before this figure: it is nowhere.
  notThere,
}

/// The first figures among [candidates], as [standOf] judges them, and whether one of them is still being read. A
/// candidate further down is asked only when one above it gave up its place, so nothing is read that is not shown.
({List<BiModule> first, bool reading}) chooseFirstFigures(
  List<BiModule> candidates,
  FigureStand Function(BiModule module) standOf,
) {
  final first = <BiModule>[];
  var reading = false;
  for (final m in candidates) {
    if (first.length == overviewFirstCount) break;
    final stand = standOf(m);
    if (stand == FigureStand.noAnswer || stand == FigureStand.notThere) continue;
    reading = reading || stand == FigureStand.reading;
    first.add(m);
  }
  return (first: first, reading: reading);
}
