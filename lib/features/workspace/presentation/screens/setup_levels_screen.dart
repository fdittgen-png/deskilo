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
import '../../domain/known_business_kind.dart';
import '../../domain/setup_answer_plan.dart';
import '../../domain/setup_journey.dart';
import '../../domain/setup_level_change.dart';
import '../../domain/setup_levels.dart';
import '../../domain/setup_opening.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/business_kind_providers.dart';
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

  /// What the questions opened with: an answer that says the same changes nothing.
  SetupOpening _opening = (answers: const SetupAnswers(), sources: const {});

  /// Until the owner answers, every process stays at what the space does.
  var _answered = false;
  final _touched = <String>{}; // answered since the last apply or reset

  /// The owner went back to the recommendation: every process follows it, whatever was answered.
  var _everything = false;

  /// The saved answers were taken over once; a later save does not
  /// overwrite what the owner is answering.
  var _restored = false;

  /// Levels the owner set by hand or by a quick start; the rest follow
  /// the recommendation.
  final _chosen = <SetupProcess, String>{};
  final _additions = <String, bool>{}; // #3704 the additions the owner switched

  /// The levels set by hand before, as saved: they stay the owner's until an answer works their process out again.
  final _kept = <SetupProcess, String>{};

  /// Unresolved answers keep their previous value and cannot be applied.
  final _unknown = <String>{};
  var _sources = <String, SetupAnswerSource>{}; // #3703 where each answer came from
  var _busy = false;
  final _reviewKey = GlobalKey();

  /// #3283 — the groups unfold and each question takes the focus, for the
  /// error summary's way to the first unresolved one.
  final _groups = {
    for (final area in SetupQuestionArea.values) area: ExpansibleController(),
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

  /// Unfolds the group of the first question of [shown] that is still open and takes the owner there.
  void _goToFirstUnknown(List<SetupQuestion> shown) {
    final first = shown.where((q) => _unknown.contains(q.id)).firstOrNull;
    if (first == null) return;
    _groups[first.area]!.expand();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final focus = _focus[first.id];
      if (focus?.context case final context?) {
        unawaited(Scrollable.ensureVisible(context));
      }
      focus?.requestFocus();
    });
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
    final said = ref.watch(saidBusinessKindsProvider);
    if (journey case AsyncLoading(hasValue: false)) return const LoadingView();
    if (said case AsyncLoading(hasValue: false, hasError: false)) return const LoadingView();
    final kinds = said.value;
    final stored = resolveEnabledFeatures(workspace.featureFlags);
    final country = workspace.countryCode;
    final saved = _restoreOnce(journey, workspace, stored, kinds);
    final plan = planSetupAnswers(
      stored: stored,
      opening: _opening,
      answers: _answers,
      kinds: kinds,
      country: country,
      byHand: (
        confirmed: confirmedSetupAnswers(_opening, touched: _touched, unknown: _unknown),
        levels: _chosen,
        additions: _additions,
        everything: _everything,
      ),
    );
    final change = plan.change;
    // a question left open and no longer shown keeps nobody from applying
    final open = {
      for (final q in plan.shown)
        if (_unknown.contains(q.id)) q.id,
    };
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
                  count: open.length,
                  onGoToFirst: () => _goToFirstUnknown(plan.shown),
                ),
                for (final MapEntry(key: id, value: questions) in _byArea(plan.shown).entries)
                  SetupQuestionGroup(
                    id: id,
                    title: switch (id) {
                      SetupQuestionArea.bookings => l10n.setupChoicesBookings,
                      SetupQuestionArea.money => l10n.setupChoicesMoney,
                      SetupQuestionArea.operations =>
                        l10n.setupChoicesOperations,
                    },
                    questions: questions,
                    answers: plan.answers,
                    unknown: open,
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
                  vector: plan.vector,
                  recommended: plan.recommended,
                  busy: _busy,
                  chosenAny: _chosen.isNotEmpty || _kept.isNotEmpty,
                  onPreset: (preset) => _choose(preset, booksPlaces: plan.booksPlaces),
                  onLevel: (p, level) => _edit(() => _chosen[p] = level),
                  onSeeDemo: (route) => _seeDemo(route, workspace.id),
                  additions: currentSetupAdditions(stored, country: country),
                  requested: plan.requested,
                  suggested: plan.suggested,
                  conflicts: change.conflicts,
                  onAddition: (id, {required on}) => _edit(() => _additions[id] = on),
                ),
                for (final gap in plan.gaps)
                  InlineBanner(
                    icon: Icons.link_off,
                    text: _gapWords(l10n, gap),
                  ),
                ...setupHeldNotes(plan.held, plan.vector, (String gap) => _gapWords(l10n, gap)),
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
          unchanged: _nothingToApply(plan, saved),
          unresolved: open.isNotEmpty,
          busy: _busy,
          disabled: plan.gaps.isNotEmpty,
          onReview: () => Scrollable.ensureVisible(_reviewKey.currentContext!),
          onApply: () => _apply(workspace, plan, saved?.version),
        ),
      ],
    );
  }

  /// The [shown] questions by their group; a group without one is left out.
  Map<SetupQuestionArea, List<String>> _byArea(List<SetupQuestion> shown) => {
    for (final area in SetupQuestionArea.values)
      if (shown.any((q) => q.area == area))
        area: [
          for (final q in shown)
            if (q.area == area) q.id,
        ],
  };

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
    _kept.clear();
    _everything = start == null;
    if (start == null) _answered = true;
  });

  /// The saved journey. Once it is loaded, and again once a conflict
  /// reloaded it, the questions open: from what the business does (its
  /// [stored] features), what it answered before and what its [kinds]
  /// usually answer.
  SetupJourney? _restoreOnce(
    AsyncValue<SetupJourney?> journey,
    Workspace workspace,
    Set<WorkspaceFeature> stored,
    Set<KnownBusinessKind>? kinds,
  ) {
    final saved = journey.value;
    if (_restored || !journey.hasValue || journey.isLoading) return saved;
    _restored = true;
    final country = workspace.countryCode;
    _opening = setupOpeningOf(
      saved: saved,
      stored: stored,
      kinds: kinds,
      country: country,
      vatRegistered: vatRegisteredOnRecord(workspace.vatRegime, workspace.vatRegimeConfirmedAt),
    );
    _answers = _opening.answers;
    _sources = {..._opening.sources};
    _unknown
      ..clear()
      ..addAll(saved?.provenance.undecided ?? const {});
    _kept.clear();
    if (saved != null) {
      final current = currentSetupLevels(stored, country: country);
      final suggested = recommendSetupLevels(_answers);
      for (final MapEntry(key: p, value: level) in saved.levels.entries) {
        if (current[p] == level && level != suggested[p]!.level) _kept[p] = level;
      }
    }
    // #3235 — back from the demo example: what was not applied yet.
    final held = _held(workspace.id);
    if (held != null) {
      _answers = held.answers;
      _answered = held.answered;
      _everything = held.everything;
      _touched
        ..clear()
        ..addAll(held.touched);
      _sources.addAll({for (final q in held.touched) q: SetupAnswerSource.owner});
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
                    touched: Set.of(_touched),
                    everything: _everything,
                  ),
                ),
    );
  }

  /// Whether applying would change nothing: no feature, and nothing new to
  /// remember — the answers are kept with what they led to, also when the
  /// space already does it.
  bool _nothingToApply(SetupAnswerPlan plan, SetupJourney? saved) =>
      plan.change.isEmpty &&
      !((_answered || _chosen.isNotEmpty) &&
          (saved == null ||
              saved.answers != plan.answers ||
              SetupProcess.values.any((p) => saved.levels[p] != plan.vector[p])));

  /// Takes the owner's answer to [key] over, or that they are not sure yet, which keeps the answer it had.
  void _answer(String key, {required bool yes, bool unknown = false}) =>
      setState(() {
        if (!unknown) _answers = _answers.withAnswer(key, yes: yes);
        _sources[key] = unknown ? SetupAnswerSource.undecided : SetupAnswerSource.owner;
        _answered = true;
        _touched.add(key);
        unknown ? _unknown.add(key) : _unknown.remove(key);
      });

  /// Forgets what was answered and chosen since the page opened: it was applied, or somebody else was faster.
  void _forget() {
    _answered = false;
    _everything = false;
    _touched.clear();
    _chosen.clear();
    _additions.clear();
  }

  /// Applies what the [plan] switches and remembers its answers and levels; switching anything off asks first.
  Future<void> _apply(Workspace workspace, SetupAnswerPlan plan, int? journeyVersion) async {
    final l10n = context.l10n;
    final SetupAnswerPlan(:change, :vector, :answers) = plan;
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
          final provenance = setupProvenanceToSave(_sources, const {}, {
            ..._chosen.keys,
            for (final MapEntry(key: p, value: level) in _kept.entries)
              if (vector[p] == level) p,
          });
          final whole = await applySetupLevelsWhole(ref, workspaceId: workspace.id, change: change,
              journey: (answers: answers, levels: vector, expectedVersion: journeyVersion, provenance: provenance));
          if (whole == null) {
            await applySetupLevels(ref, workspaceId: workspace.id, change: change);
            await saveSetupJourney(ref, workspaceId: workspace.id, answers: answers, levels: vector,
                expectedVersion: journeyVersion, provenance: provenance);
          }
          if (page.mounted) AppSnack.success(page, l10n.setupLevelsApplied);
          // The space now does what was chosen: the levels read from it.
          _kept.addAll({for (final p in _chosen.keys) p: vector[p]!});
          _opening = (answers: answers, sources: {..._sources});
          _answers = answers;
          _forget();
        } on SetupJourneyConflict catch (e, st) {
          TraceLogger.instance.log(TraceLevel.info, 'workspace', 'setup_levels_screen: SetupJourneyConflict handled', error: e, stackTrace: st);
          // The answers someone else saved are shown instead of these, never overwritten (#3713: on a server that writes
          // the change whole, these features were not applied either).
          if (page.mounted) AppSnack.error(page, l10n.setupJourneyConflict);
          _restored = false;
          _forget();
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
