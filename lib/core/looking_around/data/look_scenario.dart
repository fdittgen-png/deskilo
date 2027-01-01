// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The made-up businesses a server shows to anybody, as the public page reads them. Pure.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// Whose sight a visitor borrows.
enum LookSight {
  owner,
  member;

  /// The sight the server calls [wire], or null for one this app does not know.
  static LookSight? of(String? wire) => values.where((s) => s.name == wire).firstOrNull;
}

/// A text in several languages; English is always among them.
@immutable
class LookText {
  const LookText(this.byLanguage);

  factory LookText.fromJson(Object? json) => LookText({
    if (json is Map)
      for (final MapEntry(:key, :value) in json.entries)
        if (key is String && value is String) key: value,
  });

  final Map<String, String> byLanguage;

  /// The text in [language], else in English; empty when the file has neither.
  String of(String language) => byLanguage[language] ?? byLanguage['en'] ?? '';
}

/// One business that is shown, with the people who lend their sight.
@immutable
class LookBusiness {
  const LookBusiness({required this.id, required this.name, required this.about, required this.sights, required this.today});

  factory LookBusiness.fromJson(JsonReader r) {
    final people = r.json['sights'];
    return LookBusiness(
      id: r.string('id'),
      name: r.string('name'),
      about: LookText.fromJson(r.json['about']),
      sights: {
        if (people is Map)
          for (final sight in LookSight.values)
            if (people[sight.name] case final String person) sight: person,
      },
      today: DateTime.parse(r.string('today')),
    );
  }

  final String id;
  final String name;
  final LookText about;

  /// The made-up person behind each sight this business offers.
  final Map<LookSight, String> sights;

  /// The day the business stands on.
  final DateTime today;
}

/// A story of made-up businesses in one country.
@immutable
class LookScenario {
  const LookScenario({
    required this.key,
    required this.name,
    required this.about,
    required this.country,
    required this.firstDay,
    required this.lastDay,
    required this.businesses,
    required this.raw,
  });

  factory LookScenario.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'look_scenarios_v1');
    return LookScenario(
      key: r.string('key'),
      name: LookText.fromJson(r.json['name']),
      about: LookText.fromJson(r.json['about']),
      country: r.string('country'),
      firstDay: DateTime.parse(r.string('first_day')),
      lastDay: DateTime.parse(r.string('last_day')),
      businesses: r.objects('businesses', LookBusiness.fromJson),
      raw: r.json,
    );
  }

  final String key;
  final LookText name;
  final LookText about;
  final String country;
  final DateTime firstDay;
  final DateTime lastDay;
  final List<LookBusiness> businesses;

  /// The answer of the server, kept so that a visit outlives a reload of the page.
  final Map<String, Object?> raw;
}

/// What the public page shows.
@immutable
class LookOffer {
  const LookOffer({required this.scenarios, this.inSearchEngines = false});

  factory LookOffer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'look_scenarios_v1');
    return LookOffer(
      scenarios: [for (final s in r.json['scenarios'] as List? ?? const []) LookScenario.fromJson(s)],
      inSearchEngines: r.boolOr('in_search_engines', fallback: false),
    );
  }

  final List<LookScenario> scenarios;

  /// Whether search engines may list the page.
  final bool inSearchEngines;
}
