// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3545 step B -- the first visit: what a person with no place, no booking
// and nothing waiting meets on Home instead of three empty sections. A
// welcome, one hero card that leads to Discover (a read-only search field and
// "Search near me", the one filled-style action), the invitation card, the
// getting-started card and the way to run a business. Everything is derived
// from data the app already reads; nothing is stored.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/me_kit/me_card.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_page.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../directory/providers/messenger_providers.dart';
import '../../profile/domain/profile.dart';
import '../../profile/providers/profile_providers.dart';
import '../../workspace/domain/workspace.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/first_group.dart';
import '../application/personal_commitments.dart';
import '../application/personal_overview.dart';
import '../domain/getting_started.dart';
import '../domain/my_spaces.dart';
import '../domain/personal_workspace_refs.dart';
import '../providers/me_providers.dart';
import 'me_shell.dart';
import 'personal_overview_attention.dart';

/// A space of this server, of a linked one, or one my account names
/// elsewhere is not "nothing" (#2563).
bool noSpaceAtAll(
  PersonalWorkspaceRefs refs,
  List<Workspace> local,
  List<LinkedServerSpaces> linked,
) =>
    refs.beyondLocalSpaces.isEmpty &&
    local.isEmpty &&
    linked.every((s) => s.spaces.isEmpty);

/// Where the person stands: `firstVisit` is null while a source is still being
/// read (or failed), so the page never claims "nothing here" it has not read;
/// [facts] are the four getting-started facts, each null while unknown.
class HomeState {
  const HomeState({required this.firstVisit, required this.facts, this.loading = false});

  final bool? firstVisit;

  /// Nobody knows yet whether this is the first visit, no place is known, and no source has failed: the page waits instead
  /// of showing sections the welcome would take away again.
  final bool loading;
  final Map<StartedStep, bool?> facts;
}

/// Whether a place, or a request for one, is known from what has been read so far.
bool _placeKnown(WidgetRef ref, PersonalWorkspaceRefs? refs) =>
    (refs != null && (refs.beyondLocalSpaces.isNotEmpty || refs.refs.any((r) => r.status == RefStatus.pending))) ||
    (ref.watch(myWorkspacesProvider).value?.isNotEmpty ?? false) ||
    (ref.watch(linkedServerSpacesProvider).value?.any((s) => s.spaces.isNotEmpty) ?? false);

/// Whether a source of the first-visit decision gave a failure instead of an answer: its section says so and tries again.
bool _sourceFailed(WidgetRef ref, NextCommitment? next) {
  final finances = financesAnswer(ref);
  final answers = <AsyncValue<Object?>>[
    ref.watch(personalWorkspaceRefsProvider),
    ref.watch(myWorkspacesProvider),
    ref.watch(myReservationsWindowControllerProvider),
    finances.read,
    ref.watch(messengerInboxProvider),
  ];
  // #4414 kept: a first-visit fact; the section of the source shows the failed read
  return answers.any((a) => a.hasError && !a.hasValue) ||
      (next?.failed.isNotEmpty ?? false) ||
      finances.missing;
}

/// What the spaces say: the place fact (a place, or a pending request) and
/// whether the person has none at all; both null while a source is unread.
({bool? fact, bool? none, PersonalWorkspaceRefs? refs}) _spacesRead(
  WidgetRef ref,
) {
  final answer = ref.watch(personalWorkspaceRefsProvider);
  final local = ref.watch(myWorkspacesProvider).value;
  final linked = ref.watch(linkedServerSpacesProvider).value ?? const [];
  // #4414 kept: a first-visit fact; the page shows the failed read
  final refs = answer.hasError && !answer.isLoading
      ? null
      : refsOfCurrentAccount(answer);
  if (refs == null || local == null) return (fact: null, none: null, refs: refs);
  final nothing = noSpaceAtAll(refs, local, linked);
  final pending = refs.refs.any((r) => r.status == RefStatus.pending);
  return (fact: !nothing || pending, none: nothing, refs: refs);
}

/// What the bookings say: the next commitment (null until read) and the
/// booking fact -- any commitment in the window Home starts with.
({NextCommitment? next, bool? fact}) _bookingsRead(WidgetRef ref, DateTime now) {
  final window = ref.watch(myReservationsWindowControllerProvider).value;
  final composition = window == null
      ? null
      : ref
            .watch(
              myReservationsComposerProvider(
                MyReservationsQuery(from: window.from, to: window.to),
              ),
            )
            .value;
  final sessions = window == null
      ? null
      : ref.watch(shownMySessionsProvider(MyReservationsQuery(from: window.from, to: window.to)));
  final next = composition == null ? null : nextCommitmentOf(composition, now, sessions: sessions, nowOf: ref.watch(nowOfProvider));
  if (composition == null || next == null || next.reading) {
    return (next: next, fact: null);
  }
  final read = composition.visible.isNotEmpty;
  return (next: next, fact: read ? true : (next.complete ? false : null));
}

/// Whether the person has a name: the one given at sign-up, or the one of the personal details.
bool _hasName(Profile p) => p.fullName.trim().isNotEmpty;

/// The profile fact: a name and a photo; null while it is being read.
bool? _profileFact(AsyncValue<Profile?> profile) {
  final p = profile.value;
  return p == null ? null : _hasName(p) && p.hasAvatar;
}

/// Reads the sources once for the first-visit decision and the checklist.
HomeState homeStateOf(WidgetRef ref) {
  final profile = ref.watch(myProfileProvider);
  final now = ref.watch(realClockProvider).now();
  final spaces = _spacesRead(ref);
  final bookings = _bookingsRead(ref, now);
  // Nothing waiting: no unpaid document, undecided request or unread message.
  final items = attentionItemsOf(ref, spaces.refs);
  final next = bookings.next;
  final bool? firstVisit =
      spaces.none == null || next == null || next.reading || items == null
      ? null
      : (spaces.none! &&
            !spaces.fact! &&
            next.commitment == null &&
            next.complete &&
            items.isEmpty);
  return HomeState(
    firstVisit: firstVisit,
    loading: firstVisit == null && !_placeKnown(ref, spaces.refs) && !_sourceFailed(ref, next),
    facts: {
      StartedStep.account: profile.hasValue ? profile.value != null : null,
      StartedStep.space: spaces.fact,
      StartedStep.booking: bookings.fact,
      StartedStep.profile: _profileFact(profile),
    },
  );
}

/// What the step about the profile asks for: only what is missing.
String _profileStepLabel(AppLocalizations l10n, Profile? p) => switch ((p != null && _hasName(p), p?.hasAvatar ?? false)) {
  (true, false) => l10n.meStartedProfilePhoto,
  (false, true) => l10n.meStartedProfileName,
  _ => l10n.meStartedProfile,
};

/// The words of a first [step].
String _stepLabel(WidgetRef ref, AppLocalizations l10n, StartedStep step) => switch (step) {
  StartedStep.account => l10n.meStartedAccount,
  StartedStep.space => l10n.meStartedSpace,
  StartedStep.booking => l10n.meStartedBooking,
  StartedStep.profile => _profileStepLabel(l10n, ref.watch(myProfileProvider).value),
};

IconData _stepIcon(StartedStep step) => switch (step) {
  StartedStep.account => Icons.person_outline,
  StartedStep.space => Icons.travel_explore_outlined,
  StartedStep.booking => Icons.event_available_outlined,
  StartedStep.profile => Icons.account_circle_outlined,
};

/// One of the first steps: a finished one with its tick, the next one in the accent, the others quiet.
class _Step extends ConsumerWidget {
  const _Step({required this.row});

  final ({StartedStep step, StartedState state}) row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, t = MeTokens.of(context), done = row.state == StartedState.done;
    final (color, word) = switch (row.state) {
      StartedState.done => (t.states.success, l10n.meStartedDone),
      StartedState.next => (t.accent, l10n.meStartedNext),
      StartedState.later => (t.interactiveBorder, null),
    };
    return MeEntry(
      key: ValueKey('me-started-${row.step.name}'),
      title: _stepLabel(ref, l10n, row.step),
      hue: color,
      face: MeFace.sign(done ? Icons.check_rounded : _stepIcon(row.step), hue: color),
      corner: word == null
          ? null
          : Text(word, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color)),
      strong: row.state == StartedState.next,
      onTap: _openStep(context, row.step),
    );
  }
}

/// While first steps remain, one line at the end of Today: how many are left and which comes next ("One step left · Add
/// your name and photo"), one tap to it. All of them stand on the first visit's page. Below it the WhatsApp group of the
/// business, when it has one for the person and they are in none yet.
class FirstStepsRow extends ConsumerWidget {
  const FirstStepsRow({super.key, required this.facts});

  final Map<StartedStep, bool?> facts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, rows = startedRows(facts);
    final group = groupMayStand(facts) ? ref.watch(firstGroupProvider) : null;
    final left = rows.where((r) => r.state != StartedState.done).length;
    final next = rows.firstWhere((r) => r.state == StartedState.next).step;
    return KeyedSubtree(
      key: const ValueKey('me-first-steps-row'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MeEntry(
            key: const ValueKey('me-first-steps-open'),
            title: l10n.meStartedLeft(left, _stepLabel(ref, l10n, next)),
            face: MeFace.sign(_stepIcon(next)),
            corner: Icon(Icons.chevron_right_rounded, color: MeTokens.of(context).secondaryText),
            onTap: _openStep(context, next),
          ),
          if (group != null)
            MeEntry(
              key: const ValueKey('me-first-steps-group'),
              title: l10n.whatsappFirstStep,
              face: const MeFace.sign(Icons.groups_outlined),
              lines: [Text(group.name)],
              corner: Icon(Icons.chevron_right_rounded, color: MeTokens.of(context).secondaryText),
              onTap: () => context.push(group.address),
            ),
        ],
      ),
    );
  }
}

VoidCallback? _openStep(BuildContext context, StartedStep step) =>
    switch (step) {
      StartedStep.account => null,
      StartedStep.space ||
      StartedStep.booking => () => context.go(MeTab.discover.path),
      StartedStep.profile => () => context.go(MeTab.me.path),
    };

/// Discover with its search box focused (a person who asked for a place wants
/// to type or look, not to see an empty list first).
const String _discoverFocus = '/me/discover?focus=search';

/// The first visit.
class PersonalFirstVisit extends ConsumerStatefulWidget {
  const PersonalFirstVisit({super.key, required this.facts});

  final Map<StartedStep, bool?> facts;

  @override
  ConsumerState<PersonalFirstVisit> createState() => _FirstVisitState();
}

class _FirstVisitState extends ConsumerState<PersonalFirstVisit> {
  /// The search field only opens Discover; its controller is never typed in.
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, t = MeTokens.of(context), text = Theme.of(context).textTheme;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kReadingColumnWidth),
        child: ListView(
          key: const ValueKey('me-first-visit'),
          padding: MePage.listPadding(context),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(MeSpace.s4, MeSpace.s2, MeSpace.s4, MeSpace.s2),
              child: MeCard(
                key: const ValueKey('me-first-visit-hero'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: MeSpace.s3,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.meFindPlaceTitle,
                        style: text.titleLarge?.copyWith(color: t.text).meDisplay,
                      ),
                    ),
                    AppTextField(
                      key: const ValueKey('me-first-visit-search'),
                      controller: _search,
                      label: '',
                      readOnly: true, // field-locked: a door to the search, opened by a tap
                      onTap: () => context.go(_discoverFocus),
                      hint: l10n.meFindPlaceHint,
                      prefixIcon: const Icon(Icons.search_rounded),
                    ),
                    FilledButton(
                      key: const ValueKey('me-first-visit-browse'),
                      onPressed: () => context.go(MeTab.discover.path),
                      child: Text(l10n.meFindPlaceBrowse),
                    ),
                  ],
                ),
              ),
            ),
            MeEntry(
              key: const ValueKey('me-first-visit-invitation'),
              title: l10n.meInvitationTitle,
              face: const MeFace.sign(Icons.qr_code_2_outlined),
              lines: [Text(l10n.meInvitationBody)],
              corner: Icon(Icons.chevron_right_rounded, color: t.secondaryText),
              onTap: () => context.push(Routes.onboardingJoin),
            ),
            Column(
              key: const ValueKey('me-getting-started'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MeHeading(l10n.meStartedTitle),
                for (final row in startedRows(widget.facts)) _Step(row: row),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: MeSpace.s1, top: MeSpace.s4, right: MeSpace.s1),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: const ValueKey('me-first-visit-run'),
                  onPressed: () => context.push(Routes.onboarding),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${l10n.meRunASpace} ',
                          style: text.bodyMedium?.copyWith(color: t.secondaryText),
                        ),
                        TextSpan(text: l10n.meRunASpaceAction),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
