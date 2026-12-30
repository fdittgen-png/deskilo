// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › My data › Reservations: a person's own bookings on every host their account names, in the period they chose, each day
// under its heading as in the list of the calendar, one more page at a time. Upcoming, Past (its own period, newest first)
// and Cancelled follow the bookings' actual status, and one business can be shown alone. The guest visits, which need no
// membership, stand before them as their own kind; the classes after them.
//
// A host that fails is said over the list with its own Try again and never hides the others; what it showed before stays,
// and is said to be old. A composition read for another account is never shown.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/session/session_source.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/inline_banner.dart' show UnreadableRowsNotice;
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/me_kit/me_narrow.dart';
import '../../../../core/ui/me_kit/me_page.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../visits/domain/guest_participation.dart';
import '../../../visits/presentation/my_visits_section.dart';
import '../../../visits/providers/visits_providers.dart';
import '../../domain/my_guest_visits.dart';
import '../../domain/my_reservations.dart';
import '../../domain/my_reservations_composition.dart';
import '../../providers/reservation_providers.dart';
import 'my_reservation_card.dart';
import 'my_reservations_narrowing.dart';

/// #3634 -- what Me shows under a tab's place bookings: the classes.
typedef MyReservationsBeside = ({
  /// The businesses it has something from.
  Map<MyReservationsBusiness, String> Function(WidgetRef ref, MyReservationsQuery query) businesses,

  /// Its part of a tab; `orElse` when the places hold nothing either.
  Widget Function(MyReservationsQuery query, MyReservationsFilter filter, Widget? orElse) list,
});

class MyReservationsBody extends ConsumerStatefulWidget {
  const MyReservationsBody({super.key, this.viewOf, this.beside, this.tests});

  /// The name and the choice of the views it is one of; it has a name of its own where it stands alone.
  final MeViewOf? viewOf;
  final MyReservationsBeside? beside;

  /// The ids of the businesses of this installation that hold test data.
  final Set<String> Function(WidgetRef ref)? tests;

  @override
  ConsumerState<MyReservationsBody> createState() => _MyReservationsBodyState();
}

class _MyReservationsBodyState extends ConsumerState<MyReservationsBody> {
  /// The businesses met while the page is open: a chip stays while its business has nothing in the days shown.
  final _met = <MyReservationsBusiness, String>{};

  /// Whose they are: with another account none of them stays.
  String? _metBy;

  Map<MyReservationsBusiness, String> _businesses(MyReservationsQuery? query, MyReservationsComposition? read) {
    if (query == null || read == null) return _met;
    if (_metBy != read.principal) _met.clear();
    _metBy = read.principal;
    return _met
      ..addAll(myReservationsBusinesses(read, nameOf: (row) => row.workspaceName))
      ..addAll(widget.beside?.businesses(ref, query) ?? const {});
  }

  @override
  Widget build(BuildContext context) {
    final MyReservationsBody(:viewOf, :beside) = widget;
    final filter = ref.watch(myReservationsFilterControllerProvider);
    final past = filter.tab == MyReservationsTab.past;
    final window = past
        ? ref.watch(myPastReservationsWindowControllerProvider)
        : ref.watch(myReservationsWindowControllerProvider);
    final period = switch (window) {
      AsyncData(:final value) => value,
      _ => null,
    };
    final query = period == null
        ? null
        : MyReservationsQuery(from: period.from, to: period.to, direction: filter.tab.direction);
    final composed = query == null ? null : ref.watch(myReservationsComposerProvider(query));
    // C4 -- a composition is shown only to the account it was read for:
    // while another account's is rebuilt, nothing of it shows.
    final principal = ref.watch(sessionStateProvider.select((s) => s.value));
    final read = composed?.value, loaded = read != null && read.principal == principal ? read : null;
    final sources = _sources();
    final shown = loaded == null
        ? null
        : MyReservationsSelection(
            loaded,
            tab: filter.tab,
            business: filter.business,
            nowOf: ref.watch(nowOfProvider),
          );
    return MePage(
      title: viewOf?.title ?? context.l10n.meDataViewReservations,
      reading: shown?.slots.any((s) => s.state == MyReservationsSlotState.reading) ?? false,
      narrowing: [
        MyReservationsNarrowing(
          views: viewOf?.choice,
          filter: filter,
          period: period,
          businesses: _businesses(query, loaded),
          tests: _tests(sources),
        ),
      ],
      said: shown == null || query == null ? const [] : _failures(shown, query),
      child: switch (window) {
        // #4414 kept: _Problem is the shared read failure (ReadFailureBanner)
        AsyncError(:final error) => _Problem(
          error: error,
          onRetry: () => past
              ? ref.invalidate(myPastReservationsWindowControllerProvider)
              : ref.invalidate(myReservationsWindowControllerProvider),
        ),
        _ when shown != null && query != null && period != null => _List(
          query: query,
          loadingMore: loaded!.loadingMore,
          shown: shown,
          visits: _visits(filter, period, sources),
          beside: beside == null ? null : (orElse) => beside.list(query, filter, orElse),
        ),
        // #4414 kept: shown by _Problem, as above
        _ when query != null && composed != null && composed.hasError => _Problem(
          error: composed.error!,
          onRetry: () => ref.invalidate(myReservationsComposerProvider(query)),
        ),
        _ => const LoadingView(),
      },
    );
  }

  List<MyReservationsSource> _sources() => switch (ref.watch(myReservationsSourcesProvider)) {
    AsyncData(:final value) => value,
    _ => const [],
  };

  /// The businesses that hold test data.
  Set<MyReservationsBusiness> _tests(List<MyReservationsSource> sources) => {
    for (final source in sources)
      if (source.hostedHere)
        for (final id in widget.tests?.call(ref) ?? const <String>{}) (source: source.installationId, id: id),
  };

  /// The hosts that did not answer, each with its own Try again.
  List<Widget> _failures(MyReservationsSelection shown, MyReservationsQuery query) => [
    for (final slot in shown.slots)
      if (slot.state == MyReservationsSlotState.failed)
        if (slot.failure case final failure?)
          _Failed(
            slot: slot,
            business: shown.business,
            failure: failure,
            onRetry: () => ref.read(myReservationsComposerProvider(query).notifier).retry(slot.installationId),
          ),
  ];

  /// C4 -- the guest visits of the tab and the period. They are read from the personal home: under one business alone they
  /// show where that is one of the home's own.
  List<GuestParticipation> _visits(
    MyReservationsFilter filter,
    MyReservationsWindow period,
    List<MyReservationsSource> sources,
  ) {
    final business = filter.business;
    if (business != null && !sources.any((s) => s.hostedHere && s.installationId == business.source)) return const [];
    return [
      for (final visit in myVisitsShown(
        ref.watch(myGuestVisitsProvider).value ?? const [],
        tab: filter.tab,
        from: period.from,
        to: period.to,
        now: ref.watch(realClockProvider).now(),
      ))
        if (business == null || visit.workspaceId == business.id) visit,
    ];
  }
}

/// The sentence for a read that answered nothing usable: the typed
/// refusal's own words, a refusal every surface knows, else the plain
/// failure.
String problemWords(AppLocalizations l10n, Object error) => switch (error) {
      MyReservationsRefused(:final failure) => switch (failure) {
          MyReservationsFailure.unsupported => l10n.myReservationsUnsupported,
          MyReservationsFailure.forbidden => l10n.myReservationsForbidden,
          MyReservationsFailure.invalid => l10n.myReservationsInvalid,
          MyReservationsFailure.misconfigured => l10n.myReservationsMisconfigured,
          MyReservationsFailure.malformed ||
          MyReservationsFailure.incompatible =>
            l10n.myReservationsMalformed,
          MyReservationsFailure.noContext => l10n.myReservationsNoWorkspace,
          MyReservationsFailure.hostUnavailable =>
            l10n.myReservationsHostUnavailable,
          MyReservationsFailure.gone => l10n.myReservationsGone,
        },
      TimeoutException() => l10n.myReservationsTimedOut,
      _ => knownRefusalText(l10n, error) ?? l10n.myReservationsFailed,
    };

/// What a host is called: by the one business of it that is shown, else by all of them.
String _sourceName(AppLocalizations l10n, MyReservationsSlot slot, MyReservationsBusiness? shown) =>
    slot.source.named(shown?.id) ?? l10n.myReservationsSourceUnnamed;

/// A failed read of the bookings: the shared read failure, a typed refusal
/// (a host that does not answer this, a timeout) in its own words.
class _Problem extends StatelessWidget {
  const _Problem({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final typed = switch (error) {
      MyReservationsRefused() || TimeoutException() => problemWords(l10n, error),
      _ => knownRefusalText(l10n, error),
    };
    return ListView(
      children: [
        ReadFailureBanner(
          error: error,
          refusal: typed,
          retryKey: const ValueKey('my-reservations-retry'),
          onRetry: onRetry,
        ),
      ],
    );
  }
}

/// One host that did not answer: its name, why, and the way to ask it again. The other hosts' bookings stay.
class _Failed extends StatelessWidget {
  const _Failed({required this.slot, required this.business, required this.failure, required this.onRetry});

  final MyReservationsSlot slot;

  /// The one business that is shown; null for all of them.
  final MyReservationsBusiness? business;
  final Object failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, id = slot.installationId;
    return Column(
      key: ValueKey('my-reservations-source-failed-$id'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeNotice(
          text: l10n.myReservationsSourceProblem(_sourceName(l10n, slot, business), problemWords(l10n, failure)),
          action: l10n.commonRetry,
          actionKey: ValueKey('my-reservations-source-retry-$id'),
          onAction: onRetry,
        ),
        // C4 -- an outage: what the host showed before stays below.
        if (slot.stale) _Quiet(l10n.myReservationsSourceStale, key: ValueKey('my-reservations-source-stale-$id')),
      ],
    );
  }
}

/// What is said quietly beside the list.
class _Quiet extends StatelessWidget {
  const _Quiet(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4, vertical: MeSpace.s1),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText),
    ),
  );
}

/// The bookings of every host that answered, merged by start, each under its business's own calendar day; at the end the
/// hosts that are still read, and the button for the next page while a host says there is more.
class _List extends ConsumerWidget {
  const _List({
    required this.query,
    required this.loadingMore,
    required this.shown,
    required this.visits,
    this.beside,
  });

  final MyReservationsQuery query;
  final bool loadingMore;
  final MyReservationsSelection shown;

  /// C4 -- the guest visits of the tab and period, their own kind.
  final List<GuestParticipation> visits;

  /// #3634 -- the classes of the tab; given what to show where they hold nothing either.
  final Widget Function(Widget? orElse)? beside;

  /// C4 -- every host read again, each keeping what it showed until it
  /// answers; the visits too.
  Future<void> _refresh(WidgetRef ref) async {
    ref
      ..invalidate(myReservationsComposerProvider(query))
      ..invalidate(myGuestVisitsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, days = ref.watch(appFormatProvider).dates(DateShape.weekdayDate);
    final nowOf = ref.watch(nowOfProvider), entries = shown.entries;
    final nothing = shown.empty && visits.isEmpty
        ? MeNothing(
            key: const ValueKey('my-reservations-empty'),
            icon: Icons.event_busy_outlined,
            text: l10n.myReservationsEmpty,
          )
        : null;
    return RefreshIndicator(
      onRefresh: () => _refresh(ref),
      child: ListView(
        key: const ValueKey('my-reservations-list'),
        padding: MePage.listPadding(context),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          // #3884 -- bookings this version could not read, said in one line.
          const UnreadableRowsNotice(areas: [myReservationsArea]),
          if (visits.isNotEmpty) ...[
            const MyVisitsHeading(key: ValueKey('my-reservations-visits')),
            for (final v in visits) GuestVisitEntry(key: ValueKey('my-reservations-visit-${v.id}'), visit: v),
          ],
          for (final (i, e) in entries.indexed) ...[
            if (i == 0 || entries[i - 1].day != e.day)
              MeHeading(days.format(e.day), now: DateUtils.isSameDay(e.day, e.wall(nowOf(e.item.workspaceId)))),
            MyReservationCard(
              key: ValueKey('my-reservation-row-${e.source}-${e.item.id}'),
              entry: e,
              query: query,
            ),
          ],
          for (final slot in shown.slots)
            if (slot.state == MyReservationsSlotState.read && slot.failure != null)
              MeNotice(
                key: ValueKey('my-reservations-more-failed-${slot.installationId}'),
                icon: Icons.error_outline,
                text: problemWords(l10n, slot.failure!),
              )
            else if (slot.state == MyReservationsSlotState.reading)
              _Quiet(
                l10n.myReservationsSourceReading(_sourceName(l10n, slot, shown.business)),
                key: ValueKey('my-reservations-source-reading-${slot.installationId}'),
              ),
          if (shown.hasMore)
            Padding(
              padding: const EdgeInsets.only(top: MeSpace.s2),
              child: Center(
                child: TextButton(
                  key: const ValueKey('my-reservations-load-more'),
                  onPressed: loadingMore
                      ? null
                      : () => ref
                            .read(myReservationsComposerProvider(query).notifier)
                            .loadMore(only: shown.business?.source),
                  child: Text(loadingMore ? l10n.myReservationsLoadingMore : l10n.myReservationsLoadMore),
                ),
              ),
            ),
          ?(beside == null ? nothing : beside!(nothing)),
        ],
      ),
    );
  }
}
