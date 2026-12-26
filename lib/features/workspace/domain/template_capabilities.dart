// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1659 — finding templates by what they DO, not by the words they use.
//
// A capability is a stable id (`feature.carnets`, `policy.multi_approval`,
// `model.pay_as_you_go`) with the template fields that evidence it and a
// rule that reads those fields out of the #1655 inspection. Search maps the
// person's words onto capabilities through a vocabulary (labels in five
// languages, curated synonyms, the ids themselves) and then asks each
// template's INSPECTED configuration — a template whose description says
// "approval" but whose policies ask for one validator does not match "two
// approvals".
//
// Pure Dart: the catalog, the evaluator, the ranking and the comparison
// rows are argued with in unit tests, and the gallery, the comparison
// screen and the XLSX export (#1660/#1661) consume the same results.
import 'package:meta/meta.dart';
import 'template_inspection.dart';
import 'template_preview.dart';
import 'workspace_feature.dart';

export 'template_capability_search.dart';

/// What a template's configuration says about one capability.
enum CapabilityState {
  /// Configured, and on.
  enabled,

  /// Configured, and explicitly off.
  disabled,

  /// On, but held back by a dependency that is off, or on only by a
  /// default the target decides.
  conditional,

  /// The template says nothing: the target's own value stays.
  unspecified,

  /// Present, but a value must be supplied locally before it works.
  localInputRequired,

  /// The template cannot be applied here at all.
  incompatible,

  /// The inspection could not say.
  unknown;

  /// Only [enabled] satisfies a requirement; nothing else is promoted.
  bool get satisfies => this == CapabilityState.enabled;
}

/// Why a template got the state it did: the field that decided it.
class CapabilityEvidence {
  const CapabilityEvidence(this.state, {this.path, this.value});
  final CapabilityState state;
  final String? path;
  final Object? value;
}

/// One capability: its id, the process it belongs to and its rule.
class TemplateCapability {
  const TemplateCapability({
    required this.id,
    required this.evaluate,
    this.synonyms = const {},
  });

  /// Stable: `feature.<flag>`, `policy.*`, `model.*`, `setting.*`.
  final String id;

  /// Curated words people search with, per locale, beyond the label.
  final Map<String, List<String>> synonyms;

  final CapabilityEvidence Function(TemplateFacts facts) evaluate;
}

/// The inspection's fields, indexed for the rules.
@visibleForTesting
class TemplateFacts {
  TemplateFacts(this.inspection)
      : _byId = {
          for (final f in inspection.fields) ...{f.id: []},
        } {
    for (final f in inspection.fields) {
      _byId[f.id]!.add(f);
    }
    _inputs = {for (final r in inspection.requiredInputs) r.id};
  }

  final TemplateInspection inspection;
  final Map<String, List<TemplateFieldRecord>> _byId;
  late final Set<String> _inputs;

  List<TemplateFieldRecord> field(String id) => _byId[id] ?? const [];

  TemplateFieldRecord? first(String id) => field(id).firstOrNull;

  bool needsInput(String id) => _inputs.contains(id);

  bool get unusable =>
      inspection.status == TemplateInspectionStatus.rejected ||
      inspection.status == TemplateInspectionStatus.unsupportedVersion ||
      inspection.compatibility == TemplateCompatibility.notSupported;

  bool get unreadable => inspection.status == TemplateInspectionStatus.unknown;
}

@visibleForTesting
String featureFieldId(WorkspaceFeature f) => 'workspace.feature_flags.${f.name}';

/// A feature flag's state in a template: the explicit value, what it
/// stands on (a feature on without its parent or a need is conditional), and absence
/// meaning "the target's own value", never false.
CapabilityEvidence _featureState(TemplateFacts facts, WorkspaceFeature feature) {
  if (facts.unusable) return const CapabilityEvidence(CapabilityState.incompatible);
  if (facts.unreadable) return const CapabilityEvidence(CapabilityState.unknown);
  final id = featureFieldId(feature);
  final record = facts.first(id);
  if (record == null || record.disposition == TemplateFieldDisposition.absent) {
    return CapabilityEvidence(CapabilityState.unspecified, path: id);
  }
  if (record.disposition != TemplateFieldDisposition.present || record.value is! bool) {
    return CapabilityEvidence(CapabilityState.unknown, path: record.path);
  }
  if (record.value == false) {
    return CapabilityEvidence(CapabilityState.disabled, path: record.path, value: false);
  }
  final entry = featureManifest[feature];
  for (final above in [?entry?.requires, ...?entry?.alsoNeeds]) {
    final up = _featureState(facts, above);
    if (up.state == CapabilityState.disabled ||
        up.state == CapabilityState.conditional) {
      return CapabilityEvidence(CapabilityState.conditional,
          path: up.path ?? featureFieldId(above), value: false);
    }
  }
  return CapabilityEvidence(CapabilityState.enabled, path: record.path, value: true);
}

CapabilityEvidence _guard(TemplateFacts facts, CapabilityEvidence Function() rule) {
  if (facts.unusable) return const CapabilityEvidence(CapabilityState.incompatible);
  if (facts.unreadable) return const CapabilityEvidence(CapabilityState.unknown);
  return rule();
}

/// Validation rows asking for at least two distinct validators.
CapabilityEvidence _multiApproval(TemplateFacts facts, {Set<String>? eventTypes}) =>
    _guard(facts, () {
      final counts = facts.field('tables.validation_policies[].required_count');
      final types = facts.field('tables.validation_policies[].event_type');
      if (counts.isEmpty) {
        return const CapabilityEvidence(CapabilityState.unspecified,
            path: 'tables.validation_policies[]');
      }
      bool inScope(TemplateFieldRecord count) {
        if (eventTypes == null) return true;
        final row = count.path.substring(0, count.path.lastIndexOf('.'));
        final type = types.where((t) => t.path.startsWith(row)).firstOrNull?.value;
        return eventTypes.contains(type);
      }
      final scoped = counts.where(inScope).toList();
      if (scoped.isEmpty) {
        return const CapabilityEvidence(CapabilityState.unspecified,
            path: 'tables.validation_policies[]');
      }
      final two = scoped.where((c) => c.value is num && (c.value as num) >= 2).firstOrNull;
      if (two != null) {
        return CapabilityEvidence(CapabilityState.enabled, path: two.path, value: two.value);
      }
      return CapabilityEvidence(CapabilityState.disabled,
          path: scoped.first.path, value: scoped.first.value);
    });

/// A boolean setting: explicit true / false, absent = the target's own.
CapabilityEvidence _boolSetting(TemplateFacts facts, String id) => _guard(facts, () {
      final r = facts.first(id);
      if (r == null || r.disposition == TemplateFieldDisposition.absent) {
        return CapabilityEvidence(CapabilityState.unspecified, path: id);
      }
      if (r.value is! bool) return CapabilityEvidence(CapabilityState.unknown, path: r.path);
      return CapabilityEvidence(
          r.value == true ? CapabilityState.enabled : CapabilityState.disabled,
          path: r.path, value: r.value);
    });

/// Rows of a table exist with `active` true; gated by [feature] when set.
CapabilityEvidence _activeRows(TemplateFacts facts, String table,
        {WorkspaceFeature? feature}) =>
    _guard(facts, () {
      if (feature != null) {
        final f = _featureState(facts, feature);
        if (f.state == CapabilityState.disabled || f.state == CapabilityState.conditional) {
          return f;
        }
      }
      final active = facts.field('tables.$table[].active');
      final on = active.where((a) => a.value == true).firstOrNull;
      if (on != null) return CapabilityEvidence(CapabilityState.enabled, path: on.path, value: true);
      if (active.isNotEmpty) {
        return CapabilityEvidence(CapabilityState.disabled, path: active.first.path, value: false);
      }
      return CapabilityEvidence(CapabilityState.unspecified, path: 'tables.$table[]');
    });

/// Several fields that must all be present for the setting to be defined.
CapabilityEvidence _defined(TemplateFacts facts, List<String> ids) => _guard(facts, () {
      for (final id in ids) {
        if (facts.needsInput(id)) {
          return CapabilityEvidence(CapabilityState.localInputRequired, path: id);
        }
      }
      final present = [
        for (final id in ids)
          if (facts.first(id)?.disposition == TemplateFieldDisposition.present) id,
      ];
      if (present.length == ids.length) {
        return CapabilityEvidence(CapabilityState.enabled, path: ids.first);
      }
      return CapabilityEvidence(CapabilityState.unspecified, path: ids.first);
    });

/// The curated capabilities: outcomes people search for that no single
/// flag names. Every feature flag is a capability too (see [_capabilityCatalog]).
final List<TemplateCapability> _curatedCapabilities = [
  const TemplateCapability(
    id: 'policy.multi_approval',
    synonyms: {
      'en': ['two approvals', 'two validators', 'four eyes', 'dual approval', 'double validation'],
      'fr': ['deux validations', 'double validation', 'deux validateurs', 'quatre yeux'],
      'de': ['zwei freigaben', 'vier augen', 'doppelte freigabe', 'zwei prufer'],
      'es': ['dos aprobaciones', 'doble validacion', 'cuatro ojos', 'dos validadores'],
      'it': ['due approvazioni', 'doppia validazione', 'quattro occhi', 'due validatori'],
    },
    evaluate: _multiApproval,
  ),
  TemplateCapability(
    id: 'policy.multi_approval_refunds',
    synonyms: const {
      'en': ['two approvals for refunds', 'refund approval', 'refunds need two'],
      'fr': ['deux validations pour les remboursements', 'validation des remboursements'],
      'de': ['zwei freigaben fur erstattungen', 'erstattung freigabe'],
      'es': ['dos aprobaciones para reembolsos', 'aprobacion de reembolsos'],
      'it': ['due approvazioni per i rimborsi', 'approvazione rimborsi'],
    },
    evaluate: (f) => _multiApproval(f, eventTypes: const {'refund'}),
  ),
  TemplateCapability(
    id: 'model.pay_as_you_go',
    synonyms: const {
      'en': ['pay as you go', 'pay per use', 'usage billing', 'metered'],
      'fr': ['paiement a l usage', 'a l usage', 'facturation a l usage', 'sans abonnement'],
      'de': ['nutzungsbasiert', 'pay per use', 'abrechnung nach nutzung'],
      'es': ['pago por uso', 'facturacion por uso'],
      'it': ['pagamento a consumo', 'a consumo', 'fatturazione a consumo'],
    },
    evaluate: (f) => _boolSetting(f, 'workspace.billing_rules.usage_auto'),
  ),
  TemplateCapability(
    id: 'model.credit_packs',
    synonyms: const {
      'en': ['credit packs', 'credit pack', 'punch card', 'carnet', 'prepaid'],
      'fr': ['carnets', 'carnet', 'carte a points', 'prepaye'],
      'de': ['guthabenpakete', 'zehnerkarte', 'prepaid', 'karnet'],
      'es': ['bonos', 'bono', 'paquetes de creditos', 'prepago'],
      'it': ['carnet', 'pacchetti di crediti', 'prepagato'],
    },
    evaluate: (f) => _activeRows(f, 'credit_products', feature: WorkspaceFeature.carnets),
  ),
  TemplateCapability(
    id: 'model.subscription_plans',
    synonyms: const {
      'en': ['subscription', 'membership plans', 'monthly plan', 'plans'],
      'fr': ['abonnement', 'formules', 'forfait mensuel', 'adhesion'],
      'de': ['abonnement', 'mitgliedschaft', 'monatsplan', 'tarife'],
      'es': ['suscripcion', 'planes', 'cuota mensual', 'membresia'],
      'it': ['abbonamento', 'piani', 'mensile', 'tessera'],
    },
    evaluate: (f) => _activeRows(f, 'plans'),
  ),
  TemplateCapability(
    id: 'setting.opening_hours',
    synonyms: const {
      'en': ['opening hours', 'open days', 'business hours'],
      'fr': ['horaires d ouverture', 'heures d ouverture', 'jours d ouverture'],
      'de': ['offnungszeiten', 'geschaftszeiten', 'offnungstage'],
      'es': ['horario de apertura', 'dias de apertura'],
      'it': ['orari di apertura', 'giorni di apertura'],
    },
    evaluate: (f) => _defined(f, const [
      'workspace.booking_rules.open_weekdays',
      'workspace.booking_rules.work_start_minutes',
      'workspace.booking_rules.work_end_minutes',
    ]),
  ),
  TemplateCapability(
    id: 'setting.custom_member_form',
    synonyms: const {
      'en': ['custom membership form', 'custom fields', 'member form'],
      'fr': ['formulaire d adhesion', 'champs personnalises', 'formulaire membre'],
      'de': ['eigene felder', 'mitgliedsformular', 'benutzerdefinierte felder'],
      'es': ['campos personalizados', 'formulario de socio'],
      'it': ['campi personalizzati', 'modulo socio'],
    },
    evaluate: (f) => _activeRows(f, 'workspace_field_definitions',
        feature: WorkspaceFeature.customFields),
  ),
];

/// Every capability: the curated outcomes, then one per feature flag.
final List<TemplateCapability> _capabilityCatalog = [
  ..._curatedCapabilities,
  for (final feature in WorkspaceFeature.values)
    TemplateCapability(
      id: 'feature.${feature.name}',
      evaluate: (f) => _featureState(f, feature),
    ),
];

@visibleForTesting
final Map<String, TemplateCapability> capabilityById = {
  for (final c in _capabilityCatalog) c.id: c,
};

/// Every capability, curated first: what a search vocabulary knows words for.
List<TemplateCapability> get capabilityCatalog => _capabilityCatalog;

/// The capability [id], or null for an id no build knows.
TemplateCapability? capabilityOf(String id) => capabilityById[id];


// ── comparison ───────────────────────────────────────────────────────

enum ComparisonDifference { same, different, missing, unknown, notComparable }

/// One template's cell: its value, or why there is none.
class ComparisonCell {
  const ComparisonCell({this.value, required this.disposition, this.absent});
  final Object? value;
  final TemplateFieldDisposition disposition;
  final TemplateAbsentMeaning? absent;

  static const none = ComparisonCell(disposition: TemplateFieldDisposition.absent);
}

class ComparisonRow {
  const ComparisonRow({
    required this.path,
    required this.id,
    required this.cells,
    required this.difference,
  });

  /// Natural path (rows by their natural key) and the registry id.
  final String path, id;
  final List<ComparisonCell> cells;
  final ComparisonDifference difference;
}

/// The union of every field of [inspections], one row per concrete path,
/// in the inspections' order. A missing row is `missing`, not false; an
/// unreadable one is `unknown`; money in different currencies is
/// `notComparable` however equal the numbers look.
List<ComparisonRow> compareTemplates(List<TemplateInspection> inspections) {
  final byPath = <String, Map<int, TemplateFieldRecord>>{};
  final idOf = <String, String>{};
  for (var i = 0; i < inspections.length; i++) {
    for (final f in inspections[i].fields) {
      (byPath[f.path] ??= {})[i] = f;
      idOf[f.path] = f.id;
    }
  }
  final currencies = [
    for (final t in inspections)
      t.fields.where((f) => f.id == 'workspace.currency_code').firstOrNull?.value,
  ];
  final paths = byPath.keys.toList()..sort();
  return [
    for (final path in paths)
      () {
        final cells = [
          for (var i = 0; i < inspections.length; i++)
            if (byPath[path]![i] == null) ComparisonCell.none else ComparisonCell(
                    value: byPath[path]![i]!.value,
                    disposition: byPath[path]![i]!.disposition,
                    absent: byPath[path]![i]!.absent,
                  ),
        ];
        final id = idOf[path]!;
        ComparisonDifference diff;
        if (cells.any((c) => c.disposition == TemplateFieldDisposition.unknown)) {
          diff = ComparisonDifference.unknown;
        } else if (cells.any((c) => c.disposition != TemplateFieldDisposition.present)) {
          diff = cells.every((c) => c.disposition == cells.first.disposition)
              ? ComparisonDifference.same
              : ComparisonDifference.missing;
        } else if (id.endsWith('_cents') && currencies.toSet().length > 1) {
          diff = ComparisonDifference.notComparable;
        } else {
          final first = '${cells.first.value}';
          diff = cells.every((c) => '${c.value}' == first)
              ? ComparisonDifference.same
              : ComparisonDifference.different;
        }
        return ComparisonRow(path: path, id: id, cells: cells, difference: diff);
      }(),
  ];
}
