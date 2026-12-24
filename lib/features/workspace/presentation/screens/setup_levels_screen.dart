// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) — what the space does, from plain questions: each
// process gets the level the answers call for, with the reason in words;
// a quick start sets them all at once; any level can be changed by hand.
// Until the owner answers, every process stays at what the space does
// now; the preview names every feature the choice switches on and off,
// only the processes whose level changes take part, and switching
// anything off asks first. Applying also remembers the answers and the
// levels on the server (workspace_setup_journeys), so the screen reopens
// with them on any device; beside the questions, what the law of the
// space's country asks, from the tax reference data. Each level can be
// seen in the demo's complete space, except from inside the demo.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/demo/demo_link.dart';
import '../../../../core/demo/presentation/demo_entry_sheet.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_error_summary.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../application/process_activation.dart';
import '../../application/setup_journey_save.dart';
import '../../domain/feature_flags_write.dart';
import '../../domain/setup_candidate.dart';
import '../../domain/setup_journey.dart';
import '../../domain/setup_level_change.dart';
import '../../domain/setup_levels.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/held_setup_choices.dart';
import '../../providers/local_setup_providers.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/setup_choices_bar.dart';
import '../widgets/setup_held_notes.dart';
import '../widgets/setup_level_preview.dart';
import '../widgets/setup_levels_advanced.dart';
import '../widgets/setup_obligations_card.dart';
import '../widgets/setup_question_group.dart';

class SetupLevelsScreen extends ConsumerStatefulWidget {
  const SetupLevelsScreen({super.key});

  @override
  ConsumerState<SetupLevelsScreen> createState() => _SetupLevelsScreenState();
}

/// `tax.vat → money.invoices` in the reader's words.
String _gapWords(AppLocalizations l10n, String gap) {
  final [from, to] = gap.split(' → ');
  String words(String pair) {
    final [process, level] = pair.split('.');
    final p = SetupProcess.values.byName(process);
    return l10n.labelWithValue(
      l10n.setupProcessName(process),
      l10n.setupLevelName('${p.name}_$level'),
    );
  }

  return l10n.setupLevelsGap(words(from), words(to));
}

class _SetupLevelsScreenState extends ConsumerState<SetupLevelsScreen> {
  var _answers = const SetupAnswers();

  /// Until the owner answers, every process stays at what the space does.
  var _answered = false;
  final _touched = <String>{}; // answered since the last apply or reset

  /// The saved answers were taken over once; a later save does not
  /// overwrite what the owner is answering.
  var _restored = false;

  /// Levels the owner set by hand or by a quick start; the rest follow
  /// the recommendation.
  final _chosen = <SetupProcess, String>{};
  final _additions = <String, bool>{}; // #3704 the additions the owner switched

  /// Unresolved answers keep their previous value and cannot be applied.
  final _unknown = <String>{};
  var _sources = <String, SetupAnswerSource>{}; // #3703 where each answer came from
  var _busy = false;
  final _reviewKey = GlobalKey();

  /// #3283 — the groups unfold and each question takes the focus, for the
  /// error summary's way to the first unresolved one.
  static const _questionGroups = {
    SetupQuestionArea.bookings: ['approve_bookings', 'several_rooms_or_sites', 'public_page'],
    SetupQuestionArea.money: [
      'members_owe_money',
      'issue_invoices',
      'pay_online',
      'vat_registered',
    ],
    SetupQuestionArea.operations: [
      'association',
      'keep_books',
      'tracks_purchases',
      'door_tablet',
      'organised',
    ],
  };
  final _groups = {
    for (final id in _questionGroups.keys) id: ExpansibleController(),
  };
  final _focus = <String, FocusNode>{};

  @override
  void dispose() {
    for (final c in _groups.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  void _goToFirstUnknown() {
    for (final MapEntry(key: id, value: questions) in _questionGroups.entries) {
      final first = questions.where(_unknown.contains).firstOrNull;
      if (first == null) continue;
      _groups[id]!.expand();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final focus = _focus[first];
        if (focus?.context case final context?) {
          unawaited(Scrollable.ensureVisible(context));
        }
        focus?.requestFocus();
      });
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return Scaffold(
      appBar: pageBar(context, title: l10n.setupLevelsTitle),
      body: workspace == null ? const LoadingView() : _body(l10n, workspace),
    );
  }

  Widget _body(AppLocalizations l10n, Workspace workspace) {
    final journey = ref.watch(setupJourneyProvider(workspace.id));
    if (journey case AsyncLoading(hasValue: false)) return const LoadingView();
    final stored = resolveEnabledFeatures(workspace.featureFlags);
    final country = workspace.countryCode;
    final current = currentSetupLevels(stored, country: country);
    // #3702 — the stored flag, not the reached level (one off feature is not "no places").
    final books = stored.contains(WorkspaceFeature.placeBooking);
    final saved =
        _restoreOnce(journey, current, workspace.id, booksPlaces: books, vat: vatRegisteredOnRecord(workspace.vatRegime, workspace.vatRegimeConfirmedAt));
    // #3702 — places-aware; one answer recomputes only what it names.
    final recommended = recommendSetupLevels(_answers, booksPlaces: books);
    final checked = setupCandidate(
      current: current,
      recommended: recommended,
      chosen: _chosen,
      touched: _touched,
      answered: _answered,
    );
    final (:vector, :held) = checked;
    final asked = recommendSetupAdditions(_answers, vector);
    final requested = {for (final id in asked.asked) if (_touched.contains(id)) id: true, ..._additions};
    final change = planSetupLevels(
      stored: stored,
      current: current,
      chosen: vector,
      country: country,
      additions: requested,
    );
    final gaps = setupChangeGaps(current: current, vector: vector);
    final nothingToApply = _nothingToApply(change, saved, vector);
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: const ValueKey('setup-levels'),
            padding: AppSpacing.gutterAll,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  workspace.name,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(l10n.setupLevelsIntro),
                if (saved?.updatedByName case final String name)
                  Text(l10n.setupJourneySavedBy(name)),
                const SizedBox(height: AppSpacing.md),
                // #3283 — the unresolved answers, and a way to the first.
                FormErrorSummary(
                  count: _unknown.length,
                  onGoToFirst: _goToFirstUnknown,
                ),
                for (final MapEntry(key: id, value: questions)
                    in _questionGroups.entries)
                  SetupQuestionGroup(
                    id: id,
                    title: switch (id) {
                      SetupQuestionArea.bookings => l10n.setupChoicesBookings,
                      SetupQuestionArea.money => l10n.setupChoicesMoney,
                      SetupQuestionArea.operations =>
                        l10n.setupChoicesOperations,
                    },
                    questions: questions,
                    answers: _answers,
                    unknown: _unknown,
                    sources: _sources,
                    busy: _busy,
                    open: id == SetupQuestionArea.bookings,
                    controller: _groups[id]!,
                    focusOf: (q) => _focus.putIfAbsent(q, FocusNode.new),
                    onAnswer: _answer,
                  ),
                ExpansionTile(
                  key: const ValueKey('setup-choice-guidance'),
                  title: Text(l10n.setupGuidanceTitle),
                  children: [
                    SetupObligationsCard(country: workspace.countryCode),
                  ],
                ),
                SetupLevelsAdvanced(
                  vector: vector,
                  recommended: recommended,
                  busy: _busy,
                  chosenAny: _chosen.isNotEmpty,
                  onPreset: (preset) => _choose(preset, booksPlaces: books),
                  onLevel: (p, level) => _edit(() => _chosen[p] = level),
                  onSeeDemo: (route) => _seeDemo(route, workspace.id),
                  additions: currentSetupAdditions(stored, country: country),
                  requested: requested,
                  suggested: asked.suggested,
                  conflicts: change.conflicts,
                  onAddition: (id, {required on}) => _edit(() => _additions[id] = on),
                ),
                for (final gap in gaps)
                  InlineBanner(
                    icon: Icons.link_off,
                    text: _gapWords(l10n, gap),
                  ),
                ...setupHeldNotes(held, vector, (String gap) => _gapWords(l10n, gap)),
                Container(
                  key: _reviewKey,
                  child: SetupLevelPreview(change: change),
                ),
              ],
            ),
          ),
        ),
        SetupChoicesBar(
          workspaceName: workspace.name,
          changeCount: change.flags.length,
          unchanged: nothingToApply,
          unresolved: _unknown.isNotEmpty,
          busy: _busy,
          disabled: gaps.isNotEmpty,
          onReview: () => Scrollable.ensureVisible(_reviewKey.currentContext!),
          onApply: () => _apply(workspace, change, vector, saved?.version),
        ),
      ],
    );
  }

  /// One choice of the advanced section: a level or an addition (never while saving).
  void _edit(VoidCallback change) {
    if (!_busy) setState(change);
  }

  /// Takes a quick start over, its levels and its additions, as it fits a business that books places or none
  /// ([booksPlaces]); null goes back to the recommendation and drops what was switched by hand.
  void _choose(SetupPreset? preset, {required bool booksPlaces}) => setState(() {
    final start = preset == null ? null : setupQuickStart(preset, booksPlaces: booksPlaces);
    _chosen
      ..clear()
      ..addAll(start?.levels ?? {});
    _additions
      ..clear()
      ..addAll({for (final id in start?.additions ?? const <String>{}) id: true});
    if (start == null) _answered = true;
    if (start == null) _touched.addAll(setupQuestions);
  });

  /// The saved journey; its answers are taken over once loaded, and again
  /// once a conflict reloaded it. Without one, the questions open from what
  /// the space already does (#3076).
  SetupJourney? _restoreOnce(AsyncValue<SetupJourney?> journey,
      SetupLevelVector current, String workspaceId,
      {required bool booksPlaces, bool? vat}) {
    final saved = journey.value;
    if (!_restored && journey.hasValue && !journey.isLoading) {
      _restored = true;
      _unknown.clear();
      _answers = setupOpeningAnswers(saved, current, vatRegistered: vat);
      _sources = setupAnswerSourcesOf(saved, _answers, vatRegistered: vat);
      _unknown.addAll(saved?.provenance.undecided ?? const {});
      if (saved != null) {
        final suggested =
            recommendSetupLevels(saved.answers, booksPlaces: booksPlaces);
        for (final p in SetupProcess.values) {
          final level = saved.levels[p];
          if (level != null &&
              current[p] == level &&
              level != suggested[p]!.level) {
            _chosen[p] = level;
          }
        }
      }
      // #3235 — back from the demo example: what was not applied yet.
      final held = _held(workspaceId);
      if (held != null) {
        _answers = held.answers;
        _answered = held.answered;
        if (held.answered) _touched.addAll(setupQuestions);
        _chosen
          ..clear()
          ..addAll(held.chosen);
        _unknown
          ..clear()
          ..addAll(held.unknown);
        _additions
          ..clear()
          ..addAll(held.additions);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ref.read(heldSetupChoicesControllerProvider.notifier).clear();
          }
        });
      }
    }
    return saved;
  }

  HeldSetupChoices? _held(String workspaceId) => ref
      .read(heldSetupChoicesControllerProvider.notifier)
      .heldFor(ref.read(currentAccountIdProvider), workspaceId);

  /// #3235 — opens the demo example of a level. The answers that are not
  /// applied yet are held for the way back, once the visitor agreed; the
  /// visit applies nothing and writes nothing.
  Future<void> _seeDemo(String route, String workspaceId) async {
    final user = ref.read(currentAccountIdProvider);
    await offerDemoEntry(
      context,
      ref,
      link: DemoLink.example(to: route),
      beforeEnter: () => user == null
          ? null
          : ref
                .read(heldSetupChoicesControllerProvider.notifier)
                .hold(
                  HeldSetupChoices(
                    userId: user,
                    workspaceId: workspaceId,
                    answers: _answers,
                    answered: _answered,
                    chosen: Map.of(_chosen),
                    unknown: Set.of(_unknown),
                    additions: Map.of(_additions),
                  ),
                ),
    );
  }

  /// Whether applying would change nothing: no feature, and nothing new to
  /// remember — the answers are kept with what they led to, also when the
  /// space already does it.
  bool _nothingToApply(
    SetupLevelChange change,
    SetupJourney? saved,
    SetupLevelVector vector,
  ) =>
      change.isEmpty &&
      !((_answered || _chosen.isNotEmpty) &&
          (saved == null ||
              saved.answers != _answers ||
              SetupProcess.values.any((p) => saved.levels[p] != vector[p])));

  void _answer(String key, {required bool yes, bool unknown = false}) =>
      setState(() {
        if (!unknown) _answers = _answers.withAnswer(key, yes: yes);
        _sources[key] = unknown ? SetupAnswerSource.undecided : SetupAnswerSource.owner;
        _answered = true;
        _touched.add(key);
        unknown ? _unknown.add(key) : _unknown.remove(key);
      });

  Future<void> _apply(
    Workspace workspace,
    SetupLevelChange change,
    SetupLevelVector vector,
    int? journeyVersion,
  ) async {
    final l10n = context.l10n;
    if (change.switchOff.isNotEmpty && !await _confirmOff(l10n)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    final page = AppSnack.pageOf(context);
    await runGuarded(
      context,
      domain: 'workspace',
      message: 'setup levels apply failed',
      // #3283 — a failed save says so; Apply stays to try again.
      errorText: l10n.setupLevelsApplyFailed,
      action: () async {
        try {
          // #3713 -- one change on a server that writes it whole; else the features, then the journey
          final provenance = setupProvenanceToSave(_sources, _unknown, _chosen.keys);
          final whole = await applySetupLevelsWhole(ref, workspaceId: workspace.id, change: change,
              journey: (answers: _answers, levels: vector, expectedVersion: journeyVersion, provenance: provenance));
          if (whole == null) {
            await applySetupLevels(ref, workspaceId: workspace.id, change: change);
            await saveSetupJourney(ref, workspaceId: workspace.id, answers: _answers, levels: vector,
                expectedVersion: journeyVersion, provenance: provenance);
          }
          if (page.mounted) AppSnack.success(page, l10n.setupLevelsApplied);
          // The space now does what was chosen: the levels read from it.
          _answered = false;
          _touched.clear();
          _chosen.clear();
        } on SetupJourneyConflict catch (e, st) {
          TraceLogger.instance.log(TraceLevel.info, 'workspace', 'setup_levels_screen: SetupJourneyConflict handled', error: e, stackTrace: st);
          // The answers someone else saved are shown instead of these, never overwritten (#3713: on a server that writes
          // the change whole, these features were not applied either).
          if (page.mounted) AppSnack.error(page, l10n.setupJourneyConflict);
          _restored = false;
          _answered = false;
          _touched.clear();
          _chosen.clear();
        } on FeatureFlagsConflict catch (e, st) {
          TraceLogger.instance.log(TraceLevel.info, 'workspace', 'setup_levels_screen: FeatureFlagsConflict handled', error: e, stackTrace: st);
          // Nothing was written: the owner looks again at what is there.
          if (page.mounted) AppSnack.error(page, l10n.setupLevelsConflict);
          ref.invalidate(myWorkspacesProvider);
        }
      },
    );
    if (mounted) setState(() => _busy = false);
  }

  Future<bool> _confirmOff(AppLocalizations l10n) async =>
      await showAppDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const ValueKey('setup-levels-confirm-off'),
          content: Text(l10n.setupLevelsConfirmOff),
          actions: [
            TextButton(
              key: const ValueKey('setup-levels-confirm-off-no'),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
            FilledButton(
              key: const ValueKey('setup-levels-confirm-off-yes'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.setupLevelsApply),
            ),
          ],
        ),
      ) ??
      false;
}
