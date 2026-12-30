// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › Today, the page Me opens on: a greeting and the day, then what the person has to know and to do, each part read on
// its own and each with its own state, so one failing source never hides the others:
//
// * Next up -- the earliest own booking still to come across every workspace host my account names;
// * Needs you -- my unpaid documents, my undecided requests and my unread conversations, each record once;
// * Money -- what I owe and what is held for me, a sum per currency;
// * My places -- the first of them (favourites, then the most recently entered) and the way to all; with none, the ways to
//   one lead.
//
// Where the window is wide the day stands on the left and what needs the person beside it, on the white of the calendar's
// panels; on a phone they follow one another in the order above.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/board/board_tools.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/me_kit/me_page.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../profile/providers/profile_providers.dart';
import '../../visits/presentation/my_visits_section.dart';
import '../../workspace/domain/workspace.dart';
import '../../workspace/presentation/widgets/ended_access.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/personal_spaces_view.dart';
import '../domain/getting_started.dart';
import '../domain/greeting.dart';
import '../providers/me_providers.dart';
import '../providers/space_prefs_provider.dart';
import 'linked_spaces_section.dart';
import 'me_shell.dart';
import 'me_ways_to_a_place.dart';
import 'personal_first_visit.dart';
import 'personal_overview_attention.dart';
import 'personal_overview_sections.dart';
import 'personal_space_compact_row.dart';

/// How many places Today shows: a composition choice of this page; the way beside their heading reaches all of them.
const int _spacesPreview = 3;

class PersonalOverview extends ConsumerWidget {
  const PersonalOverview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, format = ref.watch(personalFormatProvider);
    final today = format.wall(ref.watch(realClockProvider).now()), home = homeStateOf(ref);
    final profile = ref.watch(myProfileProvider).value;
    final name = firstNameOf(firstName: profile?.identity.firstName, displayName: profile?.displayName);
    // the first visit replaces the sections; the steps that are left also end the usual page until all are done
    final first = home.firstVisit ?? false;
    return MePage(
      title: first ? _welcome(l10n, name) : _greeting(l10n, name, today),
      windowName: l10n.meTabToday,
      titleKey: const ValueKey('me-overview-greeting'),
      about: first
          ? Text(l10n.meWelcomeSubtitle)
          : Text(format.dates(DateShape.fullDate).format(today), key: const ValueKey('me-overview-date')),
      moreKey: const ValueKey('me-overview-more'),
      tools: _hasPlace(ref) ? _ways(context) : const [],
      child: home.loading
          ? const LoadingView()
          : first
          ? PersonalFirstVisit(facts: home.facts)
          : _Sections(facts: home.facts),
    );
  }

  static String _welcome(AppLocalizations l10n, String? name) =>
      name == null ? l10n.meGreetingNoName : l10n.meWelcomeTitle(name);

  static String _greeting(AppLocalizations l10n, String? name, DateTime at) => name == null
      ? l10n.meGreetingNoName
      : switch (greetingPartAt(at)) {
          GreetingPart.morning => l10n.meGreetingMorning(name),
          GreetingPart.afternoon => l10n.meGreetingAfternoon(name),
          GreetingPart.evening => l10n.meGreetingEvening(name),
        };

  /// Whether the person has a place, or asked for one. Without one, the ways to one stand among the places.
  static bool _hasPlace(WidgetRef ref) {
    final refs = refsOfCurrentAccount(ref.watch(personalWorkspaceRefsProvider));
    final local = ref.watch(myWorkspacesProvider).value ?? const <Workspace>[];
    final linked = ref.watch(linkedServerSpacesProvider).value ?? const [];
    return refs != null && !noSpaceAtAll(refs, local, linked);
  }

  /// The ways to another place.
  static List<BoardTool> _ways(BuildContext context) => [
    BoardTool.keyed(
      key: const ValueKey('me-home-join'),
      icon: Icons.qr_code_2_outlined,
      label: context.l10n.meJoinSpace,
      onPressed: () => context.push(Routes.onboardingJoin),
    ),
    BoardTool.keyed(
      key: const ValueKey('me-home-create'),
      icon: Icons.add_business_outlined,
      label: context.l10n.meCreateSpace,
      onPressed: () => context.push(Routes.onboarding),
    ),
  ];
}

/// What the person has to know and to do, beside each other where the window is wide enough for both.
class _Sections extends StatelessWidget {
  const _Sections({required this.facts});

  final Map<StartedStep, bool?> facts;

  /// The least what needs the person takes beside the day: a name, its amount and a button on one line.
  static const double _besideWidth = 360;

  /// The day has three parts of the width, what needs the person two.
  static const int _day = 3;
  static const int _beside = 2;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final least = MediaQuery.textScalerOf(context).scale(_besideWidth) * (_day + _beside) / _beside;
      final settled = facts.values.every((known) => known != null);
      const gap = SizedBox(height: MeSpace.s2);
      final sections = <Widget>[
        const EndedAccess(),
        if (room.maxWidth >= least)
          const Row(
            key: ValueKey('me-overview-expanded'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: _day,
                child: Column(children: [NextCommitmentSection(), gap, _SpacesSection()]),
              ),
              SizedBox(width: MeSpace.s4),
              Expanded(
                flex: _beside,
                child: _Beside(child: Column(children: [NeedsAttentionSection(), gap, MeMoneyCard()])),
              ),
            ],
          )
        else ...const [
          NextCommitmentSection(),
          gap,
          NeedsAttentionSection(),
          gap,
          MeMoneyCard(),
          gap,
          _SpacesSection(),
        ],
        if (settled && !startedComplete(facts)) ...[gap, FirstStepsRow(facts: facts)],
      ];
      return ListView.builder(
        key: const ValueKey('me-home-list'),
        padding: MePage.listPadding(context),
        itemCount: sections.length,
        itemBuilder: (context, i) => sections[i],
      );
    },
  );
}

/// The white of the calendar's panels, beside the day.
class _Beside extends StatelessWidget {
  const _Beside({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    return Container(
      margin: const EdgeInsetsDirectional.only(top: MeSpace.s2, end: MeLayout.dockInset),
      padding: const EdgeInsets.only(bottom: MeSpace.s3),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: MeRadius.panelAll,
        boxShadow: MeElevation.e1(t),
        border: t.isDark ? Border.all(color: t.decorativeBorder) : null,
      ),
      child: child,
    );
  }
}

/// The first of my places, and the way to all of them. With none at all, the ways to one lead.
class _SpacesSection extends ConsumerWidget {
  const _SpacesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final answer = ref.watch(personalWorkspaceRefsProvider);
    final local = ref.watch(myWorkspacesProvider).value ?? const <Workspace>[];
    final linked = ref.watch(linkedServerSpacesProvider).value ?? const [];
    // #3749 — the person's own layout answers too: unread, the preview
    // waits; failed, the section says so (Try again repeats both reads).
    final prefsRead = ref.watch(spacePrefsProvider);
    final prefsFailed = ReadsAnswer.of([prefsRead]).failure != null;
    // #4414 kept: the section below shows the failure with Try again
    final failed = answer.hasError && !answer.isLoading || prefsFailed;
    final prefs = prefsRead.value;
    final refs = failed || prefs == null ? null : refsOfCurrentAccount(answer);
    final nothing = refs != null && noSpaceAtAll(refs, local, linked);
    // Favourites first, then the spaces I entered most recently here.
    final preview = refs == null
        ? const <PersonalSpaceRow>[]
        : personalSpacePreview(
            refs,
            local,
            prefs: prefs!,
            count: _spacesPreview,
          );
    return OverviewSection(
      sectionKey: 'me-overview-spaces',
      title: l10n.meMySpaces,
      end: refs == null || nothing
          ? null
          : TextButton(
              key: const ValueKey('me-home-all-spaces'),
              onPressed: () => context.go(MeTab.spaces.path),
              child: Text(l10n.mySpacesAll),
            ),
      children: [
        if (failed)
          SourceUnavailable(
            key: const ValueKey('me-overview-spaces-unavailable'),
            text: l10n.mySpacesUnavailable,
            onRetry: () => ref
              ..invalidate(personalWorkspaceRefsProvider)
              ..invalidate(spacePrefsProvider),
          )
        else if (refs == null)
          const SectionLoading(key: ValueKey('me-overview-spaces-loading'))
        else if (nothing)
          MeNothing(
            key: const ValueKey('me-home-empty'),
            icon: Icons.meeting_room_outlined,
            text: l10n.meNoSpaceTitle,
            hint: l10n.meNoSpaceBody,
            button: MeWaysToAPlace(keys: 'me-home', onCreate: () => context.push(Routes.onboarding)),
          )
        else if (preview.isEmpty)
          // all of them are on servers this device is linked to
          const LinkedSpacesSection()
        else
          for (final row in preview) PersonalSpaceCompactRow(row: row),
        // my guest visits: beside my places, never among them
        const MyVisitsSection(),
      ],
    );
  }
}
