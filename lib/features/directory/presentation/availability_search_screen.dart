// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 slice 4 (ADR 0055, decisions 5 to 7) -- the person asks the businesses the directory listed whether they have a
// desk, a meeting room, a parking place or an office free for some dates and a party, and sees each business's own
// answer as one of seven outcomes. Offers stand side by side only under the full comparison key; one that cannot is
// shown apart with why. An incomplete search says so, never "no results". A search books nothing.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/calendar_days.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/personal_day.dart';
import '../../../core/ui/app_date_picker.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_back_button.dart';
import '../../../l10n/app_localizations.dart';
import '../application/availability_search.dart';
import '../domain/availability_answer.dart';
import '../domain/availability_outcome.dart';
import '../domain/offer_comparison.dart';
import '../providers/availability_search_providers.dart';
import '../providers/discovery_search_providers.dart';

/// The resource types a business answers as places (the read's own set).
const _resources = ['desk', 'meeting_room', 'parking', 'office'];

/// How far ahead the dates may be chosen; each business still applies its own bounds.
const _searchableDays = 365;

class AvailabilitySearchScreen extends ConsumerStatefulWidget {
  const AvailabilitySearchScreen({super.key});

  @override
  ConsumerState<AvailabilitySearchScreen> createState() =>
      _AvailabilitySearchScreenState();
}

class _AvailabilitySearchScreenState
    extends ConsumerState<AvailabilitySearchScreen> {
  final _party = TextEditingController(text: '1');
  String _resource = _resources.first;
  DateTimeRange? _dates;
  AvailabilitySearchCancel? _running;
  AvailabilitySearchResult? _result;

  @override
  void initState() {
    super.initState();
    _party.addListener(() => _edit(() {}));
    // tomorrow, so a search can start at once; the person changes it
    final tomorrow = addCalendarDays(
      personalDateOf(ref.read(clockProvider).now()),
      1,
    );
    _dates = DateTimeRange(start: tomorrow, end: tomorrow);
  }

  @override
  void dispose() {
    _running?.cancel();
    _party.dispose();
    super.dispose();
  }

  void _edit(VoidCallback change) {
    if (mounted) setState(change);
  }

  int? get _partySize {
    final n = int.tryParse(_party.text.trim());
    return n == null || n < 1 || n > 1000 ? null : n;
  }

  Future<void> _pickDates() async {
    final today = personalDateOf(ref.read(clockProvider).now());
    final picked = await showAppDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: addCalendarDays(today, _searchableDays),
      initialDateRange: _dates,
    );
    if (picked != null) _edit(() => _dates = picked);
  }

  Future<void> _search(List<PublicWorkspace> hosts) async {
    final dates = _dates;
    final party = _partySize;
    if (dates == null || party == null) return;
    final cancel = AvailabilitySearchCancel();
    _edit(() {
      _running = cancel;
      _result = null;
    });
    final clock = ref.read(clockProvider);
    final result = await searchAvailability(
      hosts: hosts,
      query: AvailabilityQuery(
        from: dates.start,
        to: addCalendarDays(dates.end, 1),
        resource: _resource,
        partySize: party,
      ),
      ask: ref.read(availabilityAskProvider),
      now: clock.now,
      cancel: cancel,
    );
    _edit(() {
      _result = result;
      if (identical(_running, cancel)) _running = null;
    });
  }

  void _open(PublicWorkspace host) {
    ref.read(discoverySearchProvider.notifier).select(host);
    context.go(Routes.discover);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final hosts = ref.watch(availabilityHostsProvider);
    return Scaffold(
      appBar: AppBar(
        // a page reached by a link has a way back
        leading: PageBackButton.fallback(context),
        title: Text(l.availabilitySearchTitle),
      ),
      body: ListView(
        padding: AppSpacing.lgAll,
        children: hosts.isEmpty
            ? [Text(l.availabilitySearchNoHosts)]
            : [
                ..._question(l, hosts),
                if (_result case final result?) ..._answers(l, hosts, result),
              ],
      ),
    );
  }

  List<Widget> _question(AppLocalizations l, List<PublicWorkspace> hosts) {
    final dates = _dates;
    final format = MaterialLocalizations.of(context);
    final days = personalFormatOf(context);
    return [
      AppDropdownField<String>(
        key: const ValueKey('availability-resource'),
        label: l.availabilitySearchResource,
        value: _resource,
        items: [for (final r in _resources) (r, _resourceWords[r]!(l))],
        onChanged: (r) => _edit(() => _resource = r ?? _resource),
      ),
      const FormGap(),
      AppTextField(
        key: const ValueKey('availability-party'),
        controller: _party,
        label: l.availabilitySearchParty,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        error: _partySize == null ? l.availabilitySearchPartyProblem : null,
      ),
      const FormGap(),
      OutlinedButton.icon(
        key: const ValueKey('availability-dates'),
        onPressed: _pickDates,
        icon: const Icon(Icons.date_range),
        label: Text(
          dates == null
              ? l.availabilitySearchPickDates
              : '${days.date(dates.start)} – ${days.date(dates.end)}',
        ),
      ),
      const FormGap(),
      Text(l.availabilitySearchNotChecked),
      const FormGap(),
      if (_running case final running?)
        OutlinedButton(
          key: const ValueKey('availability-stop'),
          onPressed: running.cancel,
          child: Text(l.availabilitySearchStop),
        )
      else
        FilledButton(
          key: const ValueKey('availability-search'),
          onPressed: _dates == null || _partySize == null
              ? null
              : () => _search(hosts),
          child: Text(format.searchFieldLabel),
        ),
      const FormGap.large(),
    ];
  }

  List<Widget> _answers(
    AppLocalizations l,
    List<PublicWorkspace> hosts,
    AvailabilitySearchResult result,
  ) {
    final now = ref.read(clockProvider).now();
    final comparison = compareOffers(result.offers, now);
    final unanswered = result.hosts
        .where((h) => h.outcome == HostOutcome.unreachable)
        .length;
    // one installation hosts several businesses under one origin: an offer is its business's through the answer it
    // came in, never by its source alone
    PublicWorkspace? hostById(String id) =>
        hosts.where((h) => h.id == id).firstOrNull;
    final offerHost = Map<Offer, PublicWorkspace?>.identity();
    for (final h in result.hosts) {
      for (final o in h.answer?.offers ?? const <Offer>[]) {
        offerHost[o] = hostById(h.workspaceId);
      }
    }
    final money = personalFormatOf(context);
    String priced(Offer o) => money
        .moneyNamed(o.terms.currency)
        .formatMinor(o.terms.priceMinor + (o.terms.mandatoryFeesMinor ?? 0));
    Widget offerTile(Offer o, {String? note, bool cheapest = false}) {
      final host = offerHost[o];
      return ListTile(
        key: ObjectKey(o),
        title: Text(host?.name ?? o.source),
        subtitle: Text(
          [
            priced(o),
            if (cheapest) l.availabilitySearchCheapest,
            ?note,
          ].join(' · '),
        ),
        trailing: host == null
            ? null
            : TextButton(
                key: ValueKey('availability-open-${host.id}'),
                onPressed: () => _open(host),
                child: Text(l.availabilitySearchOpenHost),
              ),
      );
    }

    return [
      if (result.incomplete)
        Card(
          key: const ValueKey('availability-incomplete'),
          child: Padding(
            padding: AppSpacing.mdAll,
            child: Text(l.availabilitySearchIncomplete(unanswered)),
          ),
        ),
      if (result.nothingAvailable)
        Text(
          l.availabilitySearchNoneFound,
          key: const ValueKey('availability-none'),
        ),
      for (final group in comparison.groups)
        for (final o in group.offers)
          offerTile(o, cheapest: identical(o, group.cheapest)),
      for (final (o, reason) in comparison.apart)
        offerTile(o, note: _apartWords[reason]!(l)),
      const Divider(),
      for (final h in result.hosts)
        ListTile(
          key: ValueKey('availability-host-${h.workspaceId}'),
          title: Text(hostById(h.workspaceId)?.name ?? h.source),
          subtitle: Text(_outcomeWords[h.outcome]!(l)),
        ),
    ];
  }
}

final Map<String, String Function(AppLocalizations)> _resourceWords = {
  'desk': (l) => l.serviceOfferResourceDesk,
  'meeting_room': (l) => l.serviceOfferResourceMeetingRoom,
  'parking': (l) => l.serviceOfferResourceParking,
  'office': (l) => l.serviceOfferResourceOffice,
};

final Map<HostOutcome, String Function(AppLocalizations)> _outcomeWords = {
  HostOutcome.available: (l) => l.availabilityOutcomeAvailable,
  HostOutcome.indicative: (l) => l.availabilityOutcomeIndicative,
  HostOutcome.expired: (l) => l.availabilityOutcomeExpired,
  HostOutcome.unsupported: (l) => l.availabilityOutcomeUnsupported,
  HostOutcome.unreachable: (l) => l.availabilityOutcomeUnreachable,
  HostOutcome.unavailable: (l) => l.availabilityOutcomeUnavailable,
};

final Map<NotComparableReason, String Function(AppLocalizations)> _apartWords =
    {
      NotComparableReason.unit: (l) => l.availabilityApartUnit,
      NotComparableReason.coveredTime: (l) => l.availabilityApartCoveredTime,
      NotComparableReason.resource: (l) => l.availabilityApartResource,
      NotComparableReason.partySize: (l) => l.availabilityApartPartySize,
      NotComparableReason.eligibility: (l) => l.availabilityApartEligibility,
      NotComparableReason.fees: (l) => l.availabilityApartFees,
      NotComparableReason.expired: (l) => l.availabilityApartExpired,
    };
