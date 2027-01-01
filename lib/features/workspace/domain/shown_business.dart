// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The made-up businesses a visitor may look around in, as the operator of the server reads them: the scenarios, what is shown,
// what could be shown, and how many came. Pure, but for the note that a file was none.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import '../../../core/trace/trace_logger.dart';

/// The ending of the files a scenario is read from.
const lookScenarioExtension = 'json';

/// The largest file that is read: what the server keeps, with room for line breaks and indents.
const lookScenarioMaxBytes = 500000;

/// The language every scenario has its words in.
const _always = 'en';

/// The object in the [text] of a file, or null when the file holds none; what it has to say is the server's to check.
Map<String, Object?>? lookScenarioIn(String text) {
  try {
    final file = jsonDecode(text);
    return file is Map<String, Object?> ? file : null;
  } on FormatException catch (e, st) {
    TraceLogger.instance.log(TraceLevel.info, 'instance', 'the file chosen as a scenario is no JSON', error: e, stackTrace: st);
    return null;
  }
}

/// What holds a group of made-up businesses together: its words and the days it runs through.
@immutable
class LookScenario {
  const LookScenario({
    required this.key,
    required this.names,
    required this.firstDay,
    required this.lastDay,
    required this.businesses,
  });

  /// A scenario as its file tells it.
  factory LookScenario.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'operator_shown_businesses_v1');
    return LookScenario(
      key: r.string('key'),
      names: {for (final MapEntry(:key, :value) in r.objectOrEmpty('name').entries) key: '$value'},
      firstDay: r.string('first_day'),
      lastDay: r.string('last_day'),
      businesses: r.objects('businesses', (b) => b.string('name')),
    );
  }

  final String key;

  /// Its name by language; English is always there.
  final Map<String, String> names;

  /// The first and the last day, as `yyyy-mm-dd`.
  final String firstDay;
  final String lastDay;

  /// The names of its businesses.
  final List<String> businesses;

  /// Its name in [language], in English where it has none.
  String nameIn(String language) => names[language] ?? names[_always] ?? key;
}

/// A business visitors may look at, or that waits for others to be shown too.
@immutable
class ShownBusiness {
  const ShownBusiness({
    required this.id,
    required this.name,
    required this.scenario,
    required this.since,
    required this.open,
    required this.owner,
    this.member,
    this.waitsFor = const [],
  });

  /// One entry of what is shown.
  factory ShownBusiness.fromJson(JsonReader r) => ShownBusiness(
    id: r.string('business_id'),
    name: r.string('name'),
    scenario: r.string('scenario'),
    since: r.dateTime('since'),
    open: r.boolOr('open', fallback: false),
    owner: r.stringOrNull('owner') ?? '',
    member: r.stringOrNull('member'),
    waitsFor: r.strings('waits_for'),
  );

  final String id;
  final String name;

  /// The key of its scenario.
  final String scenario;
  final DateTime since;

  /// Whether visitors get in: only once every business it deals with is shown as well.
  final bool open;

  /// Whose eyes visitors look with: an owner, and a member where there is one.
  final String owner;
  final String? member;

  /// The businesses it deals with that are not shown.
  final List<String> waitsFor;

  /// The same entry once [other] is shown as well: open when it was the last it waited for.
  ShownBusiness withoutWaitingFor(String other) {
    final left = [for (final name in waitsFor) if (name != other) name];
    return ShownBusiness(
      id: id,
      name: name,
      scenario: scenario,
      since: since,
      open: open || (waitsFor.isNotEmpty && left.isEmpty),
      owner: owner,
      member: member,
      waitsFor: left,
    );
  }

  /// The same entry with every name put through [invented], which is given the key of the name and the name.
  ShownBusiness named(String Function(String key, String real) invented) => ShownBusiness(
    id: id,
    name: invented(id, name),
    scenario: scenario,
    since: since,
    open: open,
    owner: invented('$id/owner', owner),
    member: member == null ? null : invented('$id/member', member!),
    waitsFor: [for (final other in waitsFor) invented(other, other)],
  );
}

/// A test business at rest that could be shown, with the scenarios that name it.
typedef ShowableBusiness = ({String id, String name, List<String> scenarios});

/// How many people looked around on a day, and how often.
typedef LookDay = ({String day, int visitors, int visits});

/// Everything the section of the examples shows.
@immutable
class ShownBusinesses {
  const ShownBusinesses({this.scenarios = const [], this.shown = const [], this.couldBe = const [], this.days = const []}) : locked = false;

  /// The session has no second factor yet, so the server does not say.
  const ShownBusinesses.locked() : scenarios = const [], shown = const [], couldBe = const [], days = const [], locked = true;

  /// The answer of `operator_shown_businesses_v1`.
  factory ShownBusinesses.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'operator_shown_businesses_v1');
    final scenarios = r.list('scenarios').map(LookScenario.fromJson).toList();
    return ShownBusinesses(
      scenarios: scenarios,
      shown: r.objects('shown', ShownBusiness.fromJson),
      couldBe: r.objects('could_be', (b) => showable(b.string('business_id'), b.string('name'), scenarios)),
      days: r.objects('days', (d) => (day: d.string('day'), visitors: d.integer('visitors'), visits: d.integer('visits'))),
    );
  }

  /// The business [id] called [name] with those of [scenarios] that name it.
  static ShowableBusiness showable(String id, String name, List<LookScenario> scenarios) =>
      (id: id, name: name, scenarios: [for (final s in scenarios) if (s.businesses.contains(name)) s.key]);

  final List<LookScenario> scenarios;
  final List<ShownBusiness> shown;
  final List<ShowableBusiness> couldBe;

  /// The last days on which somebody came, the newest first.
  final List<LookDay> days;
  final bool locked;

  /// The same with other [scenarios], [shown] or [couldBe]: which scenario names a business that could be shown is found anew.
  ShownBusinesses changed({List<LookScenario>? scenarios, List<ShownBusiness>? shown, List<ShowableBusiness>? couldBe}) {
    final known = scenarios ?? this.scenarios;
    return ShownBusinesses(
      scenarios: known,
      shown: shown ?? this.shown,
      couldBe: [for (final b in couldBe ?? this.couldBe) showable(b.id, b.name, known)],
      days: days,
    );
  }

  /// The same with every name of a business and of a person put through [invented].
  ShownBusinesses named(String Function(String key, String real) invented) => ShownBusinesses(
    scenarios: scenarios,
    shown: [for (final b in shown) b.named(invented)],
    couldBe: [for (final b in couldBe) (id: b.id, name: invented(b.id, b.name), scenarios: b.scenarios)],
    days: days,
  );
}
