// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the businesses answered to a search for a free place: the offers that can be compared, the cheapest named, those
// that cannot with why, and under them how each business answered. A search that is not whole says so, never "no results".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/kit/test_mark.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/availability_answer.dart';
import '../domain/availability_outcome.dart';
import '../domain/offer_comparison.dart';
import 'place_look.dart';

class AvailabilityAnswers extends ConsumerWidget {
  const AvailabilityAnswers({super.key, required this.hosts, required this.result, required this.onOpen});

  /// The businesses that were asked.
  final List<PublicWorkspace> hosts;
  final AvailabilitySearchResult result;
  final ValueChanged<PublicWorkspace> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n, comparison = compareOffers(result.offers, ref.read(realClockProvider).now());
    final unanswered = result.hosts.where((h) => h.outcome == HostOutcome.unreachable).length;
    // one installation hosts several businesses under one origin: an offer is its business's through the answer it
    // came in, never by its source alone
    final by = {for (final host in hosts) host.id: host};
    final offerHost = Map<Offer, PublicWorkspace?>.identity();
    for (final h in result.hosts) {
      for (final offer in h.answer?.offers ?? const <Offer>[]) {
        offerHost[offer] = by[h.workspaceId];
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: MeSpace.s4),
        if (result.incomplete)
          MeNotice(
            key: const ValueKey('availability-incomplete'),
            text: l.availabilitySearchIncomplete(unanswered),
          ),
        if (result.nothingAvailable)
          MeNothing(
            key: const ValueKey('availability-none'),
            icon: Icons.event_busy_outlined,
            text: l.availabilitySearchNoneFound,
          ),
        for (final group in comparison.groups)
          for (final offer in group.offers)
            _offer(context, offer, offerHost[offer], cheapest: identical(offer, group.cheapest)),
        for (final (offer, reason) in comparison.apart)
          _offer(context, offer, offerHost[offer], note: _apartWords[reason]!(l)),
        MeHeading(l.availabilitySearchAnswers),
        for (final h in result.hosts) _answer(context, h, by[h.workspaceId]),
      ],
    );
  }

  /// One business's price for the dates, and the way to it.
  Widget _offer(BuildContext context, Offer offer, PublicWorkspace? host, {String? note, bool cheapest = false}) {
    final l = context.l10n, text = Theme.of(context).textTheme, terms = offer.terms;
    final price = personalFormatOf(
      context,
    ).moneyNamed(terms.currency).formatMinor(terms.priceMinor + (terms.mandatoryFeesMinor ?? 0));
    return MeEntry(
      key: ObjectKey(offer),
      title: host?.name ?? offer.source,
      hue: host == null ? null : placeHueOf(context, host),
      face: host == null ? null : PlaceFace(host, keys: 'availability-offer-${host.id}', size: MeLayout.faceSize),
      corner: (host?.isTest ?? false) ? const TestMark() : null,
      lines: [
        Text(price, style: text.labelLarge?.copyWith(color: MeTokens.of(context).text)),
        if (cheapest) MeSignLine(Icons.sell_outlined, child: Text(l.availabilitySearchCheapest)),
        if (note != null) Text(note),
      ],
      button: host == null
          ? null
          : FilledButton.tonal(
              key: ValueKey('availability-open-${host.id}'),
              onPressed: () => onOpen(host),
              child: Text(l.availabilitySearchOpenHost),
            ),
    );
  }

  /// How one business answered, those that have something first to the eye.
  Widget _answer(BuildContext context, HostResult answer, PublicWorkspace? host) => MeEntry(
    key: ValueKey('availability-host-${answer.workspaceId}'),
    title: host?.name ?? answer.source,
    corner: (host?.isTest ?? false) ? const TestMark() : null,
    hue: host == null ? null : placeHueOf(context, host),
    standing: switch (answer.outcome) {
      HostOutcome.available || HostOutcome.indicative => MeStanding.settled,
      HostOutcome.expired ||
      HostOutcome.unsupported ||
      HostOutcome.unreachable ||
      HostOutcome.unavailable => MeStanding.past,
    },
    lines: [Text(_outcomeWords[answer.outcome]!(context.l10n))],
  );
}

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
