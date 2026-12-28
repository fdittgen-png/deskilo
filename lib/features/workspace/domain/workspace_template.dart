// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1120 — a stored floor plan somebody can start a space from, or share.
//
// The row is `workspace_templates` (0196/0199). Reading it is governed by
// ONE server predicate, `workspace_template_readable`: builtin and public
// for everyone signed in, private for the owning workspace's owners,
// shared for them plus the addresses the owner invited. The client never
// decides who may see a template; it shows what the server returned.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'configuration_refusal.dart';
import 'template_contents.dart';

export 'configuration_rows.dart';
export 'template_contents.dart';

/// Who may see a template. Wire values by name.
enum TemplateVisibility {
  /// Ships with the product; belongs to nobody.
  builtin,

  /// The owning workspace's owners only.
  private,

  /// The owners, plus the e-mail addresses they invited.
  shared,

  /// Everyone signed in — the library.
  public,

  /// A value this build does not know (#1088): shown, never acted on.
  unknown;

  static TemplateVisibility fromDb(String? raw) =>
      TemplateVisibility.values.asNameMap()[raw] ?? TemplateVisibility.unknown;
}

/// The plans that ship with the product and that this build has words for.
enum BuiltinTemplate {
  /// Two floors with eight seats and nothing else.
  tiny('tiny'),

  /// A French coworking association, with its fees and its roles.
  associationFr('association_fr'),

  /// A built-in plan of a newer server: shown in its stored words.
  unknown('');

  const BuiltinTemplate(this.key);

  /// The template's key on the server.
  final String key;
}

/// A stored floor plan somebody can start a business from, or share.
class WorkspaceTemplate implements SystemStamped {
  const WorkspaceTemplate({
    required this.id,
    required this.key,
    required this.name,
    this.description = '',
    this.visibility = TemplateVisibility.private,
    this.ownerWorkspaceId,
    this.floorPlan = const [],
    this.entities = const ['floor_plan'],
    this.schemaVersion = 1,
    this.templateVersion = 1,
    this.tags = const [],
    this.regional = const RegionalSuggestion(),
    this.kinds = const [],
    this.nameWords = const {},
    this.descriptionWords = const {},
    this.configuration = const {},
    this.holds = const {},
    this.system = SystemColumns.none,
  });

  /// #992 — the server's stamp on this row.
  @override
  final SystemColumns system;

  final String id;
  final String key;
  final String name;
  final String description;
  final TemplateVisibility visibility;

  /// Null for a builtin. The owning workspace decides who may see it.
  final String? ownerWorkspaceId;

  /// `export_floor_plan` shape: levels → offices → desks → seats. Prices,
  /// storage paths and the site name are stripped server-side before a
  /// snapshot is stored (`strip_template_plan`).
  final List<Object?> floorPlan;

  /// #1276 — the deployable entities the snapshot carries (0229). Everything
  /// saved before it carries `floor_plan` alone and applies as it did.
  final List<String> entities;

  /// The snapshot's format; a server that does not know it refuses to apply.
  final int schemaVersion;

  /// Bumped each time the owners publish over the same key.
  final int templateVersion;

  final List<String> tags;

  /// #1656 — where the template was made, offered at creation only.
  final RegionalSuggestion regional;

  /// The kinds of business it is meant for, by their code, the main one first; empty where it does not say, and from an
  /// older server.
  final List<String> kinds;

  /// [name] in the other languages, by their code; empty for a template in one language.
  final Map<String, String> nameWords;

  /// [description] in the other languages, by their code.
  final Map<String, String> descriptionWords;

  /// What it sets up beside the plan, as it is stored; empty from a search, which answers without it.
  final Map<String, Object?> configuration;

  /// The counts a search answers instead of the contents, only what is not zero; empty for a stored row, and from an older
  /// server.
  final Map<String, Object?> holds;

  /// What it sets up, counted: by the server where it says so, else from the configuration itself.
  TemplateContents get contents => holds.isEmpty ? TemplateContents.of(configuration) : TemplateContents.stated(holds);

  /// More than a floor plan: hours, prices, rules or features travel too.
  bool get carriesConfiguration => entities.any((e) => e != 'floor_plan');

  /// Which built-in plan this is; null for a template somebody saved, whatever its key.
  BuiltinTemplate? get builtin => visibility != TemplateVisibility.builtin
      ? null
      : BuiltinTemplate.values.firstWhere((b) => b.key == key, orElse: () => BuiltinTemplate.unknown);

  /// Owned by [workspaceId]'s owners — the rows they may edit and share.
  bool ownedBy(String? workspaceId) =>
      ownerWorkspaceId != null && ownerWorkspaceId == workspaceId;

  /// "2 levels · 4 desks · 8 seats" — what a card says at a glance.
  ({int levels, int desks, int seats}) get counts {
    if (floorPlan.isEmpty) {
      final stated = JsonReader.orEmpty(holds);
      int of(String what) => stated.intOrNull(what) ?? 0;
      return (levels: of('levels'), desks: of('desks'), seats: of('seats'));
    }
    var desks = 0;
    var seats = 0;
    for (final level in floorPlan.whereType<Map<Object?, Object?>>()) {
      for (final office in (level['offices'] as List<Object?>? ?? const <Object?>[]).whereType<Map<Object?, Object?>>()) {
        for (final desk in (office['desks'] as List<Object?>? ?? const <Object?>[]).whereType<Map<Object?, Object?>>()) {
          desks++;
          seats += (desk['seats'] as List<Object?>? ?? const <Object?>[]).length;
        }
      }
    }
    return (levels: floorPlan.length, desks: desks, seats: seats);
  }

  factory WorkspaceTemplate.fromRow(Map<String, dynamic> row) =>
      WorkspaceTemplate(
        system: SystemColumns.fromRow(row),
        id: row['id'] as String,
        key: row['key'] as String? ?? '',
        name: row['name'] as String? ?? '',
        description: row['description'] as String? ?? '',
        visibility: TemplateVisibility.fromDb(row['visibility'] as String?),
        ownerWorkspaceId: row['owner_workspace_id'] as String?,
        floorPlan: (row['floor_plan'] as List?)?.cast<Object?>() ?? const [],
        entities: [
          for (final e in row['entities'] as List? ?? const ['floor_plan']) '$e'
        ],
        schemaVersion: (row['schema_version'] as num?)?.toInt() ?? 1,
        templateVersion: (row['template_version'] as num?)?.toInt() ?? 1,
        tags: [for (final t in row['tags'] as List? ?? const <Object?>[]) '$t'],
        regional: RegionalSuggestion.fromJson(row['regional']),
        kinds: [for (final k in JsonReader.orEmpty(row).list('kinds')) '$k'],
        nameWords: _wordsOf(row, 'name'),
        descriptionWords: _wordsOf(row, 'description'),
        configuration: JsonReader.orEmpty(JsonReader.orEmpty(row).raw('configuration')).json.cast<String, Object?>(),
        holds: JsonReader.orEmpty(JsonReader.orEmpty(row).raw('holds')).json.cast<String, Object?>(),
      );

  /// The text of [field] by language: a stored row keeps its words under the English text, a search answers them under
  /// the name of the field.
  static Map<String, String> _wordsOf(Map<String, Object?> row, String field) {
    final words = JsonReader.orEmpty(row).raw('words');
    if (words is! Map) return const {};
    final own = words[row[field]] ?? words[field];
    return {
      if (own is Map)
        for (final MapEntry(:key, :value) in own.entries)
          if (value is String && value.isNotEmpty) '$key': value,
    };
  }
}

/// A template key from a name: lower-case, digits and underscores, which
/// is what the column's check constraint accepts (`^[a-z][a-z0-9_]{0,39}$`).
String templateKeyFrom(String name) {
  final slug = name
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final safe = slug.isEmpty || !RegExp(r'^[a-z]').hasMatch(slug) ? 't_$slug' : slug;
  return safe.length > 40 ? safe.substring(0, 40) : safe;
}

/// #1656 — a template's suggested region for a NEW space (0277): the
/// source workspace's country, currency, timezone and language. Never
/// applied to an existing space, and at creation only by choice.
class RegionalSuggestion {
  const RegionalSuggestion({this.countryCode, this.currencyCode, this.timezone, this.locale});

  final String? countryCode;
  final String? currencyCode;
  final String? timezone;
  final String? locale;

  bool get isEmpty => countryCode == null && currencyCode == null && timezone == null;

  /// Whether it differs from what the form holds now.
  bool differsFrom({required String countryCode, required String currencyCode, required String timezone}) =>
      !isEmpty &&
      ((this.countryCode != null && this.countryCode != countryCode.toUpperCase()) ||
          (this.currencyCode != null && this.currencyCode != currencyCode.trim().toUpperCase()) ||
          (this.timezone != null && this.timezone != timezone.trim()));

  factory RegionalSuggestion.fromJson(Object? json) {
    if (json is! Map) return const RegionalSuggestion();
    // Fail-closed (#2387): a value of the wrong shape reads as absent.
    final r = JsonReader.of(json, context: 'regional_suggestion');
    String? text(String key, RegExp shape) {
      final v = r.textOrAbsent(key);
      return v != null && shape.hasMatch(v) ? v : null;
    }

    return RegionalSuggestion(
      countryCode: text('country_code', RegExp(r'^[A-Z]{2}$')),
      currencyCode: text('currency_code', RegExp(r'^[A-Z]{3}$')),
      timezone: text('timezone', RegExp(r'^.{1,64}$')),
      locale: text('locale', RegExp(r'^[a-z]{2}$')),
    );
  }
}

/// #1656 — what applying a template did with its floor-plan prices (0278).
enum TemplatePriceOutcome {
  /// The template carries no prices.
  none,

  /// Same currency: the prices were applied.
  applied,

  /// Another currency: every price here was left as it was.
  currencyMismatch;

  static TemplatePriceOutcome fromResult(Object? result) =>
      switch (result is Map ? result['prices'] : null) {
        'applied' => TemplatePriceOutcome.applied,
        'currency_mismatch' => TemplatePriceOutcome.currencyMismatch,
        _ => TemplatePriceOutcome.none,
      };
}

/// #1656/#1657 — what applying a template reported: its prices, and the
/// validation policies left for local choice of named validators (0281).
class TemplateApplyResult {
  const TemplateApplyResult({
    this.prices = TemplatePriceOutcome.none,
    this.validationBlocked = const [],
    this.status = TemplateApplyStatus.applied,
    this.refused = const [],
  });
  final TemplatePriceOutcome prices;
  final List<String> validationBlocked;

  /// #4028 — what the template left out: its prices when its business
  /// counts in another currency, its tax rates when it is in another country.
  final List<ConfigurationRefusal> refused;

  /// #1658 — applied, replayed, or refused as stale/conflicting (0282).
  final TemplateApplyStatus status;

  factory TemplateApplyResult.fromResult(Object? result) => TemplateApplyResult(
        status: switch (result is Map ? result['status'] : null) {
          'stale' => TemplateApplyStatus.stale,
          'conflict' => TemplateApplyStatus.conflict,
          'replayed' => TemplateApplyStatus.replayed,
          _ => TemplateApplyStatus.applied,
        },
        prices: TemplatePriceOutcome.fromResult(result),
        validationBlocked: [
          for (final t in (result is Map && result['validation_blocked'] is List
              ? result['validation_blocked'] as List
              : const []))
            '$t',
        ],
        refused: ConfigurationRefusal.listFrom(result),
      );
}

/// #1658 — whether the reviewed revision was applied (0282).
enum TemplateApplyStatus {
  applied,

  /// The same request again: its recorded result, applied once.
  replayed,

  /// The template changed since it was reviewed: nothing applied.
  stale,

  /// The request id was used for something else: nothing applied.
  conflict;

  bool get tookEffect => this == TemplateApplyStatus.applied || this == TemplateApplyStatus.replayed;
}
