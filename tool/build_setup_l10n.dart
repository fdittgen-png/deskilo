// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Builds web/setup_l10n.js — every word the setup questionnaire
// (web/setup.html) shows, in the five locales the app ships (#1366).
//
// Two sources, never a third:
//
//  * The app's own ARB catalogue (lib/l10n/app_<locale>.arb) for anything
//    the app already names: each WorkspaceFeature's name and description
//    (resolved through the same getters featureName/featureDescription
//    use), each permission (perm*), each validation domain (eventType*)
//    and each country (countryName*). The questionnaire used to keep a
//    sixth, French-only copy of the feature catalogue; it drifted from
//    the app the way copies do.
//  * web/setup_l10n/setup_<locale>.json for the page's own prose — step
//    explanations, validation messages, buttons. Those strings exist only
//    on this page, so they stay out of the app's ARB (and out of the
//    generated AppLocalizations the app would carry for nothing).
//
// The output is committed and published beside setup.html, which loads it
// before its own script. test/lint/setup_l10n_test.dart regenerates it in
// memory and fails on any difference.
//
// Usage:
//   dart run tool/build_setup_l10n.dart

import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/country/country_catalog.dart';
import 'package:deskilo/core/jurisdiction/installed_legal_forms.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/locale/report_language.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/vat_exemption_reasons.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/setup_obligations.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/domain/workspace_process.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

/// The locales the page offers — the app's own, English first.
const setupLocales = ['en', 'fr', 'de', 'es', 'it'];

/// The generated resource setup.html loads.
const setupL10nOutput = 'web/setup_l10n.js';

/// #1330 — the business catalogue setup.html groups its switches by:
/// `workspaceProcesses` as data, not words. The words (each process's and
/// subprocess's title and description) ride in [setupL10nOutput], so the
/// page never keeps a sixth copy of the process taxonomy either. The XML
/// the page exports stays feature-keyed; this file changes what it
/// SHOWS, never what it writes. #2923 — the same file carries the
/// registries the page used to copy by hand ([setupRegistryData]).
const setupCatalogueOutput = 'web/setup_catalogue.js';

/// Where the page-only strings live, one JSON object per locale.
String setupStringsPath(String locale) => 'web/setup_l10n/setup_$locale.json';

const _featureNames = 'lib/features/workspace/presentation/feature_names.dart';
const _featureCopy = 'lib/features/workspace/presentation/feature_copy.dart';

/// #2923 — the validation domains the questionnaire offers a card for, in
/// its order, each with the switch its card needs (null: always offered).
/// Typed, so a renamed event type or feature fails to compile here instead
/// of drifting on the page. `adjustment` keeps its card although the
/// app's settings screen dropped it (#816): the page asks what it asked.
const setupValidationDomains = <(EventType, WorkspaceFeature?)>[
  (EventType.payment, WorkspaceFeature.moneyTab),
  (EventType.expense, WorkspaceFeature.moneyTab),
  (EventType.serviceCharge, WorkspaceFeature.services),
  (EventType.quota, null),
  (EventType.reservationDelete, WorkspaceFeature.deletionRequests),
  (EventType.roleChange, null),
  (EventType.memberJoin, null),
  (EventType.reservation, null),
  (EventType.spaceReservation, WorkspaceFeature.levelBooking),
  (EventType.invoicePayment, WorkspaceFeature.invoicing),
  (EventType.adjustment, WorkspaceFeature.moneyTab),
  (EventType.invoiceWriteoff, WorkspaceFeature.invoicing),
  (EventType.priceNegotiation, null),
  (EventType.expenseSchedule, WorkspaceFeature.scheduledExpenses),
  (EventType.paymentTermsChange, WorkspaceFeature.memberPaymentTerms),
  (EventType.invoiceIssue, null),
  (EventType.invoiceVoid, null),
  (EventType.refund, null),
  (EventType.memberStatusChange, null),
  (EventType.subscriptionChange, null),
  (EventType.matrixChange, null),
  (EventType.leaseChange, WorkspaceFeature.premisesLease),
  (EventType.commitmentVariance, WorkspaceFeature.purchases),
];

/// The key a questionnaire stores a domain's answers under: the event
/// type's wire name, except `service` — what the page has always called
/// the service-charge domain, so a saved questionnaire keeps loading.
String setupDomainKey(EventType type) =>
    type == EventType.serviceCharge ? 'service' : type.dbName;

/// `WorkspaceFeature.x => l10n.someKey` in [source], as `x -> someKey`.
///
/// Read from the Dart source rather than restated here, so a feature whose
/// label getter is renamed changes the questionnaire with it.
Map<String, String> _getterMap(String source) => {
  for (final m in RegExp(
    r'WorkspaceFeature\.(\w+)\s*=>\s*l10n\??\.(\w+)',
  ).allMatches(source))
    m.group(1)!: m.group(2)!,
};

String _getter(Map<String, String> map, WorkspaceFeature f, String file) =>
    map[f.name] ??
    (throw StateError(
      '$file has no `WorkspaceFeature.${f.name} => '
      'l10n.<key>` arm — the setup questionnaire reads its label there',
    ));

String _camel(String snake) => snake
    .split('_')
    .map((p) => p.isEmpty ? p : p[0].toUpperCase() + p.substring(1))
    .join();

/// #2868 — the arms of an ICU `{key, select, a{…} b{…} other{…}}`
/// message, by name; the `other` arm only when [keepOther] (for the keyed
/// selects it merely repeats the key).
Map<String, String> _selectArms(
  String message,
  String key, {
  bool keepOther = false,
}) {
  final head = RegExp(r'^\{\s*\w+\s*,\s*select\s*,').firstMatch(message);
  if (head == null) throw StateError('"$key" is not an ICU select message');
  final arms = <String, String>{};
  var i = head.end;
  while (true) {
    final open = message.indexOf('{', i);
    if (open < 0) break;
    final name = message.substring(i, open).trim();
    var depth = 0;
    var end = open;
    for (; end < message.length; end++) {
      if (message[end] == '{') depth++;
      if (message[end] == '}' && --depth == 0) break;
    }
    if (name != 'other' || keepOther) {
      arms[name] = message.substring(open + 1, end);
    }
    i = end + 1;
  }
  return arms;
}

/// #3485 — the arms of a dictionary label that is one ARB key per case: the
/// cases are the arms of its method in `lib/l10n/dictionary_labels.dart`.
Map<String, String> _labelArms(
  Map<String, dynamic> arb,
  String label,
  String locale,
) {
  final source = File('lib/l10n/dictionary_labels.dart').readAsStringSync();
  final start = source.indexOf(' String $label(');
  if (start < 0) {
    throw StateError('"$label" is neither an ARB select nor a dictionary label');
  }
  final next = source.indexOf('  /// The `', start);
  final block = source.substring(start, next < 0 ? source.length : next);
  return {
    for (final m in RegExp(r"'((?:[^'\\]|\\.)*)' => (\w+)").allMatches(block))
      m.group(1)!: _arbString(arb, m.group(2)!, locale),
  };
}

/// #2868 — the words of the questions step: the app's own, so the page and
/// the levels screen ask the same questions in the same words.
Map<String, dynamic> _journeyWords(Map<String, dynamic> arb, String locale) {
  Map<String, String> select(String key, {bool keepOther = false}) =>
      arb.containsKey(key)
      ? _selectArms(_arbString(arb, key, locale), key, keepOther: keepOther)
      : _labelArms(arb, key, locale);
  return {
    'question': select('setupQuestion'),
    'process': select('setupProcessName'),
    'level': select('setupLevelName'),
    // #3283 — what each level lets the business do, as the app's review says.
    'outcome': select('setupLevelOutcome'),
    'reason': select('setupReason'),
    'preset': select('setupPresetName'),
    'threshold': select('setupObligationThreshold', keepOther: true),
    'duty': {
      for (final MapEntry(:key, :value) in _dutyKeys.entries)
        key: _arbString(arb, value, locale),
    },
    's': {for (final k in _journeyStrings) k: _arbString(arb, k, locale)},
  };
}

/// The e-invoicing duties of the `mandate` rows, by the ARB key the app's
/// e-invoice sheet names them with.
const _dutyKeys = {
  'receive_all': 'eInvoiceMandateReceiveAll',
  'issue_large': 'eInvoiceMandateIssueLarge',
  'issue_all': 'eInvoiceMandateIssueAll',
  'e_reporting': 'eInvoiceMandateEReporting',
  'invoice_records': 'eInvoiceMandateInvoiceRecords',
};

/// The levels screen's plain strings the questions step shows too.
const _journeyStrings = [
  'setupLevelsTitle',
  'setupLevelsQuestions',
  'setupLevelsPresets',
  'setupLevelsChoice',
  'setupLevelsGap',
  'setupAnswerUnknown',
  'setupAnswerSourceInferred',
  // #3704 -- the additions beside the levels
  'setupAdditionsTitle',
  'setupAdditionDoorTablet',
  'setupAdditionDoorTabletDesc',
  'setupAdditionPaymentReminders',
  'setupAdditionPaymentRemindersDesc',
  'setupAdditionCarnets',
  'setupAdditionCarnetsDesc',
  'setupAdditionGuestPasses',
  'setupAdditionGuestPassesDesc',
  'setupAdditionReportDesign',
  'setupAdditionReportDesignDesc',
  'setupAdditionStock',
  'setupAdditionStockDesc',
  'setupAdditionCustom',
  'setupAnswerSourceEarlier',
  'setupAnswerUnknownNote',
  'setupChoicesBookings',
  'setupChoicesMoney',
  'setupChoicesOperations',
  'setupChoicesAdvanced',
  'setupChoicesNeedsDecision',
  'setupChoicesManual',
  'setupChoicesReset',
  'setupObligationsTitle',
  'setupObligationUnconfirmed',
  'setupObligationNone',
  'setupObligationSource',
  'eInvoiceMandateSince',
  'eInvoiceMandateFrom',
];

Map<String, dynamic> _readJson(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

String _arbString(Map<String, dynamic> arb, String key, String locale) {
  final value = arb[key];
  if (value is! String || value.trim().isEmpty) {
    throw StateError(
      'lib/l10n/app_$locale.arb has no "$key" — the setup '
      'questionnaire reads it; add it to the fragments and run build_arb',
    );
  }
  return value;
}

/// #4501 -- the VATEX exemption reasons' names and legal wordings, which the app names too: `vatex<stem>Label` and,
/// where it differs from the name, `vatex<stem>Text`.
Map<String, String> _vatexWords(Map<String, dynamic> arb, String locale) => {
      for (final codes in vatRateExemptionCodes.values)
        for (final code in codes)
          for (final kind in ['Label', 'Text'])
            if (arb.containsKey('vatex${vatexArbStem(code)}$kind'))
              'vatex${vatexArbStem(code)}$kind': _arbString(arb, 'vatex${vatexArbStem(code)}$kind', locale),
    };

/// The whole resource, as the file's exact text.
String buildSetupL10n() {
  final names = _getterMap(File(_featureNames).readAsStringSync());
  final descriptions = _getterMap(File(_featureCopy).readAsStringSync());

  final out = <String, dynamic>{};
  for (final locale in setupLocales) {
    final arb = _readJson('lib/l10n/app_$locale.arb');
    final strings = _readJson(setupStringsPath(locale));
    out[locale] = {
      's': {...strings, ..._vatexWords(arb, locale)},
      'feature': {
        for (final f in WorkspaceFeature.values)
          f.name: [
            _arbString(arb, _getter(names, f, _featureNames), locale),
            _arbString(arb, _getter(descriptions, f, _featureCopy), locale),
          ],
      },
      'process': {
        for (final p in workspaceProcesses)
          p.key: [
            _arbString(arb, p.titleKey, locale),
            _arbString(arb, p.descriptionKey, locale),
          ],
      },
      'subprocess': {
        for (final p in workspaceProcesses)
          for (final sp in p.subprocesses)
            sp.key: [
              _arbString(arb, sp.titleKey, locale),
              _arbString(arb, sp.descriptionKey, locale),
            ],
      },
      'perm': {
        for (final p in WorkspacePermission.values)
          p.wireName: _arbString(
            arb,
            'perm${p.wireName[0].toUpperCase()}${p.wireName.substring(1)}',
            locale,
          ),
      },
      'domain': {
        for (final (type, _) in setupValidationDomains)
          setupDomainKey(type): _arbString(
            arb,
            'eventType${_camel(type.dbName)}',
            locale,
          ),
      },
      'country': {
        for (final c in CountryCatalog.countries)
          c.code: _arbString(arb, 'countryName${c.code}', locale),
      },
      'journey': _journeyWords(arb, locale),
    };
  }
  const encoder = JsonEncoder.withIndent(' ');
  return '// SPDX-License-Identifier: AGPL-3.0-or-later\n'
      '// GENERATED by tool/build_setup_l10n.dart from the app ARB catalogue '
      'and web/setup_l10n/.\n'
      '// Do not edit: change the sources and run '
      '`dart run tool/build_setup_l10n.dart`.\n'
      'window.SETUP_L10N=${encoder.convert(out)};\n';
}

/// The process catalogue, as the file's exact text: process → subprocess
/// → feature keys, in registry order. Read from `workspaceProcesses`, the
/// one registry the Features screen, the resolver and the search use.
/// #2923 — and the registry data the page used to hand-copy
/// ([setupRegistryData]).
String buildSetupCatalogue() {
  final processes = [
    for (final p in workspaceProcesses)
      {
        'key': p.key,
        'subprocesses': [
          for (final sp in p.subprocesses)
            {
              'key': sp.key,
              'features': [for (final f in sp.capabilities) f.name],
            },
        ],
      },
  ];
  const encoder = JsonEncoder.withIndent(' ');
  return '// SPDX-License-Identifier: AGPL-3.0-or-later\n'
      '// GENERATED by tool/build_setup_l10n.dart from workspaceProcesses '
      '(#1330), setup_levels.dart, the bundled tax reference (#2868) and the '
      'app\'s registries (#2923).\n'
      '// Do not edit: change the Dart sources and run '
      '`dart run tool/build_setup_l10n.dart`.\n'
      'window.SETUP_REGISTRY=${encoder.convert(setupRegistryData())};\n'
      'window.SETUP_PROCESSES=${encoder.convert(processes)};\n'
      'window.SETUP_LEVELS=${encoder.convert(setupLevelsData())};\n'
      'window.SETUP_OBLIGATIONS=${encoder.convert(setupObligationsData())};\n';
}

/// #2868 — the level table, the presets and the recommendation rules, as
/// the questions step of setup.html runs them: the same data the levels
/// screen reads, so the page cannot recommend anything the app would not.
Map<String, Object?> setupLevelsData() => {
  'questions': setupQuestions,
  // #3704 -- the additions beside the levels, and the catalogue they belong to
  'catalogueVersion': setupAdditionsCatalogueVersion,
  'additions': [
    for (final a in setupAdditions)
      {
        'id': a.id,
        'process': a.process.name,
        'needs': a.needs,
        'features': [
          for (final f in WorkspaceFeature.values)
            if (a.features.contains(f)) f.name,
        ],
      },
  ],
  'legacyAdditions': {
    for (final MapEntry(key: p, value: byLevel) in setupLegacyAdditions.entries)
      p.name: {for (final MapEntry(key: level, value: ids) in byLevel.entries) level: [...ids]},
  },
  'evidence': {
    for (final MapEntry(key: q, value: e) in setupQuestionEvidence.entries)
      q: {'process': e.process.name, 'level': e.level},
  },
  'processes': [
    for (final MapEntry(key: process, value: levels) in setupLevels.entries)
      {
        'key': process.name,
        'levels': [
          for (final l in levels)
            {
              'id': l.id,
              'features': [
                for (final f in WorkspaceFeature.values)
                  if (l.features.contains(f)) f.name,
              ],
              'needs': {
                for (final MapEntry(:key, :value) in l.needs.entries)
                  key.name: value,
              },
            },
        ],
      },
  ],
  'presets': {
    for (final MapEntry(key: preset, value: vector) in setupPresets.entries)
      preset.name: {
        for (final p in SetupProcess.values) p.name: vector[p],
      },
  },
  'rules': {
    for (final MapEntry(key: process, value: rules)
        in setupRecommendationRules.entries)
      process.name: [
        for (final r in rules)
          {
            'level': r.level,
            'reason': r.reason,
            'any': [
              for (final q in setupQuestions)
                if (r.anyOf.contains(q)) q,
            ],
            // #3702 — only for a business that books (true) or books no (false)
            // places; omitted when the rule does not care.
            'places': ?r.whenPlaces,
          },
      ],
  },
};

/// The copy of the tax reference data the app ships (the instance bundle).
const _taxReferenceBundle = 'assets/instance/tax_reference.json';

TaxReferenceSet _bundledTaxReference() => TaxReferenceSet.parse(
  jsonDecode(File(_taxReferenceBundle).readAsStringSync()),
);

/// #2923 — what the page needs of the app's registries, each read from its
/// Dart owner so the page keeps no copy that could drift:
///
///  * `features` — every [WorkspaceFeature], in enum order, with the default
///    a NEW workspace gets ([defaultFeatureFlagsForNewWorkspace], tier-aware);
///  * `requires` / `availableIn` — [featureManifest]'s tree and countries;
///  * `permissions` — [WorkspacePermission] in the roles screen's order;
///  * `defaultMatrix` — the co-owner holds every permission, the admin and
///    the member what [everydayMatrix] gives them;
///  * `domains`, `domainGates`, `domainEventTypes` — [setupValidationDomains];
///  * `invoicingCountries` — the catalogue countries the bundled reference
///    lets the app issue for (the same `issuesFor` `legalProfileOf` asks);
///  * `countries` — [CountryCatalog]: code, currency, time zone, scheme;
///  * `reminders` — [DunningRules.defaults] (#3888): what an owner who never
///    opens the reminders step starts with, the app's and the server's.
Map<String, Object?> setupRegistryData() {
  final defaults = defaultFeatureFlagsForNewWorkspace();
  final permissions = [for (final p in WorkspacePermission.values) p.wireName];
  final everyday = everydayMatrix();
  final reference = _bundledTaxReference();
  return {
    'features': [
      for (final f in WorkspaceFeature.values) [f.name, defaults[f.name] == true],
    ],
    'requires': {
      for (final f in WorkspaceFeature.values)
        if (featureManifest[f]!.requires case final parent?) f.name: parent.name,
    },
    'availableIn': {
      for (final f in WorkspaceFeature.values)
        if (featureManifest[f]!.availableIn case final countries?)
          f.name: countries.toList(),
    },
    'permissions': permissions,
    'defaultMatrix': {
      'co_owner': permissions,
      'admin': everyday['admin'],
      'member': everyday['member'],
    },
    'domains': [for (final (type, _) in setupValidationDomains) setupDomainKey(type)],
    'domainGates': {
      for (final (type, gate) in setupValidationDomains)
        if (gate != null) setupDomainKey(type): gate.name,
    },
    'domainEventTypes': {
      for (final (type, _) in setupValidationDomains)
        if (setupDomainKey(type) != type.dbName) setupDomainKey(type): type.dbName,
    },
    'invoicingCountries': [
      for (final c in CountryCatalog.countries)
        if (reference.issuesFor(c.code)) c.code,
    ]..sort(),
    // #3850 — where the business must choose its document language: the
    // countries with more than one shipped language, from the reference rows.
    'documentLanguageCountries': [
      for (final c in CountryCatalog.countries)
        if (choosesDocumentLanguage(reference.documentLanguagesOf(c.code)?.languages ?? const []))
          c.code,
    ]..sort(),
    // #3852 — with the country's usual paper and the papers it allows.
    'countries': [
      for (final c in CountryCatalog.countries)
        [c.code, c.currencyCode, c.defaultTimezone, c.scheme.name, c.paper.wire,
          [for (final p in c.papers) p.wire]],
    ],
    // #3852 — where invoices end on a payment slip (why only A4).
    'paymentSlipCountries': [
      for (final c in CountryCatalog.countries)
        if (paymentSlipOf(c.code) != null) c.code,
    ]..sort(),
    // #4535 — the legal forms each country lists, and the phrase that states the share capital in each language: the page picks
    // the form from the same list the app does and composes the same mention.
    'legalForms': {
      for (final c in CountryCatalog.countries)
        if (installedLegalForms(c.code) case final forms when forms.isNotEmpty)
          c.code: [
            for (final e in forms) [e.code, e.abbreviation, e.name, e.takesCapital, e.association],
          ],
    },
    'legalFormPhrases': {
      for (final locale in setupLocales)
        locale: _arbString(
          jsonDecode(File('lib/l10n/app_$locale.arb').readAsStringSync()) as Map<String, dynamic>,
          'invoiceLegalFormCapitalPhrase',
          locale,
        ),
    },
    'reminders': {
      'levels': DunningRules.defaults.levels,
      'firstDays': DunningRules.defaults.firstAfterDays,
      'betweenDays': DunningRules.defaults.betweenDays,
      'automatic': DunningRules.defaults.automatic,
    },
  };
}

/// #2868 — what the law of each country the page offers asks, from the
/// bundled reference rows: the page works offline, so it carries them.
/// A country without rows is left out; the page then says to ask an
/// accountant.
Map<String, Object?> setupObligationsData() {
  final reference = _bundledTaxReference();
  return {
    for (final c in CountryCatalog.countries)
      if (setupObligations(c.code, reference: reference) case final rows
          when rows.isNotEmpty)
        c.code: [for (final o in rows) o.toJson()],
  };
}

void main() {
  File(setupL10nOutput).writeAsStringSync(buildSetupL10n());
  stdout.writeln('wrote $setupL10nOutput');
  File(setupCatalogueOutput).writeAsStringSync(buildSetupCatalogue());
  stdout.writeln('wrote $setupCatalogueOutput');
}
