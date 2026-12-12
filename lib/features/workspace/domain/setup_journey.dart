// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 — the owner's answers to the setup questions and the levels they
// chose, as the server keeps them (workspace_setup_journeys): one per
// workspace, shared by everyone who configures it, so the levels screen
// reopens with them on any device. Never configuration: the features are
// what applying the levels wrote; the journey only remembers why. Every
// write is made against the version it read. An imported workspace file
// may carry the same answers and levels as its `<profile>`.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:xml/xml.dart';

import '../../../core/codes/pg_code.dart';
import 'setup_levels.dart';

/// The level of each process in [levels] (process name → level id) that
/// this app knows; any other process or level is left out.
SetupLevelVector _knownSetupLevels(Map<String, Object?> levels) => {
  for (final p in SetupProcess.values)
    if (levels[p.name] case final String level
        when setupLevels[p]!.any((l) => l.id == level))
      p: level,
};

/// #3703 (ADR 0054) -- where an answer came from. A record is read from the business itself, never stored as said.
enum SetupAnswerSource {
  owner('owner'),
  record('record'),
  kind('kind'),
  inferred('inferred'),
  undecided('undecided'),
  earlier('earlier');

  const SetupAnswerSource(this.wire);

  final String wire;

  /// The source named [wire]; null for one this app does not know (it is left out: the answer reads as earlier).
  static SetupAnswerSource? of(Object? wire) {
    for (final s in values) {
      if (s.wire == wire) return s;
    }
    return null;
  }
}

/// #3703 (ADR 0054) -- where a level came from.
enum SetupLevelSource {
  owner('owner'),
  kind('kind'),
  recommendation('recommendation'),
  earlier('earlier');

  const SetupLevelSource(this.wire);

  final String wire;

  /// The source named [wire]; null for one this app does not know.
  static SetupLevelSource? of(Object? wire) {
    for (final s in values) {
      if (s.wire == wire) return s;
    }
    return null;
  }
}

/// #3703 -- the questions-and-levels catalogue this app asks; a journey records the one it was saved against.
const setupCatalogueVersion = setupAdditionsCatalogueVersion; // #3704: 2, the catalogue with additions

/// #3703 (ADR 0054) -- where each answer and level of a journey came from, and what is still undecided. Nothing stored
/// (a journey from before 1137) means every answer and level is [SetupAnswerSource.earlier]: kept, offered for
/// confirmation, never taken as said.
class SetupProvenance {
  const SetupProvenance({
    this.answerSources = const {},
    this.levelSources = const {},
    this.undecided = const {},
    this.catalogueVersion,
  });

  /// question -> source, for the answers whose source is known.
  final Map<String, SetupAnswerSource> answerSources;
  final Map<SetupProcess, SetupLevelSource> levelSources;

  /// The questions answered "not sure yet": their boolean is no answer.
  final Set<String> undecided;
  final int? catalogueVersion;

  /// Where the answer to [question] came from.
  SetupAnswerSource answerSource(String question) =>
      undecided.contains(question) ? SetupAnswerSource.undecided : answerSources[question] ?? SetupAnswerSource.earlier;

  /// Where the level of [process] came from.
  SetupLevelSource levelSource(SetupProcess process) => levelSources[process] ?? SetupLevelSource.earlier;

  /// What a save stores: every source but a record's (a record is read, never stored) and an undecided one (kept in
  /// [undecided]).
  Map<String, String> get storedAnswerSources => {
    for (final MapEntry(:key, :value) in answerSources.entries)
      if (value != SetupAnswerSource.record && value != SetupAnswerSource.undecided) key: value.wire,
  };

  Map<String, String> get storedLevelSources => {
    for (final MapEntry(:key, :value) in levelSources.entries) key.name: value.wire,
  };

  /// The provenance [r] reads: the answer of `get_setup_journey`, or a file's.
  static SetupProvenance fromJson(JsonReader r) => SetupProvenance(
    answerSources: {
      for (final MapEntry(:key, :value) in r.objectOrEmpty('answer_sources').entries)
        key: ?SetupAnswerSource.of(value),
    },
    levelSources: {
      for (final p in SetupProcess.values)
        p: ?SetupLevelSource.of(r.objectOrEmpty('level_sources')[p.name]),
    },
    undecided: {...r.strings('undecided_answers')},
    catalogueVersion: r.intOrNull('catalogue_version'),
  );

  /// #3703 -- what a file's provenance is worth here: nothing in a workspace file proves which business wrote it, so
  /// an owner's or a kind's answer is offered again as earlier, an assumed or undecided one stays so, a record is read
  /// from this business's own record (dropped here), and every level is earlier.
  SetupProvenance get asImported => SetupProvenance(
    answerSources: {
      for (final MapEntry(:key, :value) in answerSources.entries)
        if (value != SetupAnswerSource.record)
          key: switch (value) {
            SetupAnswerSource.owner || SetupAnswerSource.kind => SetupAnswerSource.earlier,
            _ => value,
          },
    },
    undecided: {...undecided},
    catalogueVersion: catalogueVersion,
  );

  /// This provenance with [question] answered by the owner, or left undecided.
  SetupProvenance withAnswer(String question, {required bool undecided}) => SetupProvenance(
    answerSources: {...answerSources, question: SetupAnswerSource.owner},
    levelSources: levelSources,
    undecided: undecided ? {...this.undecided, question} : {...this.undecided}..remove(question),
    catalogueVersion: catalogueVersion,
  );
}

/// #3703 -- where the questionnaire's answers come from when it opens: the saved journey's sources, or, for a business
/// that saved none, assumed from what it already does (a question whose evidence its levels reach is assumed yes; the
/// others are asked).
/// A confirmed VAT regime ([vatRegistered], null while none is confirmed) answers `vat_registered` from the record.
Map<String, SetupAnswerSource> setupAnswerSourcesOf(SetupJourney? saved, SetupAnswers prefilled, {bool? vatRegistered}) => {
  for (final q in setupQuestions)
    if (q == 'vat_registered' && vatRegistered != null)
      q: SetupAnswerSource.record
    else if (saved != null)
      q: saved.provenance.answerSource(q)
    else if (setupQuestionEvidence.containsKey(q) && prefilled[q])
      q: SetupAnswerSource.inferred,
};

/// #3703 -- the answers the questionnaire opens with: the saved ones, or those the levels already stand for; a
/// confirmed VAT regime ([vatRegistered]) answers `vat_registered` whatever was said before, as the business's record.
SetupAnswers setupOpeningAnswers(SetupJourney? saved, SetupLevelVector current, {bool? vatRegistered}) {
  final answers = saved?.answers ?? setupAnswersFromLevels(current);
  return vatRegistered == null ? answers : answers.withAnswer('vat_registered', yes: vatRegistered);
}

/// #3703 -- whether [regime] (a `VatRegime` wire value) confirmed at [confirmedAt] registers the business for VAT; null
/// while the regime is not confirmed, so the questionnaire asks.
bool? vatRegisteredOnRecord(String regime, DateTime? confirmedAt) =>
    confirmedAt == null ? null : regime == 'vat_registered';

/// #3703 -- what a save of the questionnaire stores: the answers' [sources], the [undecided] questions, and each level
/// as the owner's where they [chosen] it, the recommendation's otherwise.
SetupProvenance setupProvenanceToSave(
  Map<String, SetupAnswerSource> sources,
  Set<String> undecided,
  Iterable<SetupProcess> chosen,
) => SetupProvenance(
  answerSources: {...sources},
  levelSources: {
    for (final p in SetupProcess.values)
      p: chosen.contains(p) ? SetupLevelSource.owner : SetupLevelSource.recommendation,
  },
  undecided: {...undecided},
  catalogueVersion: setupCatalogueVersion,
);

/// The journey the server holds for one workspace.
class SetupJourney {
  const SetupJourney({
    required this.answers,
    required this.levels,
    required this.version,
    this.updatedByName,
    this.provenance = const SetupProvenance(),
  });

  /// #3703 -- where each answer and level came from; empty (all earlier) for a journey saved before 1137.
  final SetupProvenance provenance;

  final SetupAnswers answers;

  /// The level of each process the owner applied; a process this app does
  /// not know, or a level it does not have, is left out.
  final SetupLevelVector levels;

  /// The version a later save is made against.
  final int version;

  /// Who saved it last, as documents print a name; null when unknown.
  final String? updatedByName;

  /// `get_setup_journey`'s answer; null when nothing was saved yet.
  static SetupJourney? fromJson(Object? json) {
    if (json == null) return null;
    final r = JsonReader.of(json, context: 'get_setup_journey');
    final levels = r.objectOrEmpty('levels');
    return SetupJourney(
      answers: SetupAnswers.fromJson(r.objectOrEmpty('answers')),
      levels: _knownSetupLevels(levels),
      version: r.integer('version'),
      updatedByName: r.stringOrNull('updated_by_name'),
      provenance: SetupProvenance.fromJson(r),
    );
  }
}

/// The journey moved since it was read — another configurer saved theirs.
/// Nothing was written: the caller shows the stored answers again.
class SetupJourneyConflict implements Exception {
  const SetupJourneyConflict(this.message);

  /// The server raises this state with a message starting with
  /// [messagePrefix] (save_setup_journey).
  static const String sqlState = PgCode.serializationFailure;
  static const String messagePrefix = 'setup journey changed:';

  /// Whether a server error with [code] and [message] is this conflict.
  static bool isConflict(String? code, String? message) =>
      code == sqlState && (message?.startsWith(messagePrefix) ?? false);

  final String message;

  @override
  String toString() => 'SetupJourneyConflict: $message';
}

/// #2868 — the `<profile>` inside a workspace file's `<setup>`: each
/// answer, and the level each process reached.
class SetupProfile {
  const SetupProfile({
    required this.answers,
    required this.levels,
    this.provenance = const SetupProvenance(),
    this.additions = const {},
  });

  final SetupAnswers answers;
  final SetupLevelVector levels;

  /// #3703 -- where each answer came from as the file says (`source`, and `value="undecided"`); read through
  /// [SetupProvenance.asImported] before it is kept.
  final SetupProvenance provenance;

  /// #3704 -- each addition as the file says (`on`, `off`, `partial`), unknown ids included: the file's features are
  /// what an import applies; these say what the page meant, and an id this app does not know is reported, never dropped.
  final Map<String, String> additions;

  /// The additions this app does not know (written by a newer version): kept visible as unsupported.
  Set<String> get unsupportedAdditions => {
    for (final id in additions.keys)
      if (setupAdditionOf(id) == null) id,
  };

  /// The profile of the workspace file [xml], a file the former setup
  /// questionnaire wrote; null when it carries none (made without the
  /// questions step, or exported by the app). Answers
  /// and levels this app does not know are left out, as in a stored
  /// journey.
  static SetupProfile? fromWorkspaceXml(String xml) {
    final profile = XmlDocument.parse(
      xml,
    ).rootElement.getElement('setup')?.getElement('profile');
    if (profile == null) return null;
    final answerTags = [
      for (final a in profile.findElements('answer'))
        if (a.getAttribute('question') case final String q) (q, a.getAttribute('value'), a.getAttribute('source')),
    ];
    return SetupProfile(
      answers: SetupAnswers.fromJson({for (final (q, value, _) in answerTags) q: value == 'true'}),
      provenance: SetupProvenance(
        answerSources: {for (final (q, _, source) in answerTags) q: ?SetupAnswerSource.of(source)},
        undecided: {for (final (q, value, _) in answerTags) if (value == 'undecided') q},
        catalogueVersion: int.tryParse(profile.getAttribute('catalogue') ?? ''),
      ),
      additions: {
        for (final a in profile.findElements('addition'))
          if ((a.getAttribute('id'), a.getAttribute('value')) case (final String id, final String value)
              when _additionValues.contains(value))
            id: value,
      },
      levels: _knownSetupLevels({
        for (final l in profile.findElements('level'))
          if (l.getAttribute('of') case final String p)
            p: l.getAttribute('value'),
      }),
    );
  }
}

/// The states a file's `<addition value=…>` may carry; any other value is no statement.
const _additionValues = {'on', 'off', 'partial'};
