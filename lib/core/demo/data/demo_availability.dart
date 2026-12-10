// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 slice 4 -- what the Demo's businesses answer an availability search, so each outcome is seen: the space and
// the Quai each quote a day desk (comparable, the Quai cheaper), Zurich has room at its list price in its own
// currency, Les Halles answered before the person last asked (expired), and the practice answers no desk search.
import '../../../features/directory/domain/availability_answer.dart';

/// How long a Demo answer holds, as the read publishes it.
const _answerTtl = Duration(minutes: 5);

/// How long a Demo quote holds.
const _quoteHolds = Duration(minutes: 30);

/// How long ago Les Halles answered: past its answer's expiry.
const _staleBy = Duration(minutes: 10);

/// The Demo's answer to [question] from [host], at [now].
AvailabilityAsk demoAvailabilityAsk(DateTime Function() now) =>
    (host, question) async {
      final at = now();
      AvailabilityAnswer answer(
        AvailabilityStatus status, {
        List<Offer> offers = const [],
        Duration age = Duration.zero,
        String zone = 'Europe/Paris',
      }) => AvailabilityAnswer(
        status: status,
        checkedAt: at.subtract(age),
        expiresAt: at.subtract(age).add(_answerTtl),
        timeZone: zone,
        notChecked: const [
          'opening_hours',
          'booking_rules',
          'quota',
          'eligibility',
          'approval',
        ],
        offers: offers,
      );
      Offer desk(
        int priceMinor, {
        String currency = 'EUR',
        OfferCertainty certainty = OfferCertainty.quoted,
      }) => Offer(
        source: host.source,
        terms: OfferTerms(
          currency: currency,
          priceMinor: priceMinor,
          taxTreatment: PublicTaxTreatment.included,
          certainty: certainty,
          unit: OfferUnit.day,
          resource: question.resource,
          partySize: question.partySize,
          eligibility: 'anyone',
          mandatoryFeesMinor: 0,
          validUntil: certainty == OfferCertainty.quoted
              ? at.add(_quoteHolds)
              : null,
        ),
      );
      if (question.resource != 'desk') {
        return answer(AvailabilityStatus.unsupported);
      }
      return switch (host.id) {
        'ws-1' => answer(AvailabilityStatus.available, offers: [desk(2500)]),
        'demo-quai' => answer(
          AvailabilityStatus.available,
          offers: [desk(2200)],
        ),
        'demo-zurich' => answer(
          AvailabilityStatus.available,
          offers: [
            desk(4500, currency: 'CHF', certainty: OfferCertainty.indicative),
          ],
          zone: 'Europe/Zurich',
        ),
        'demo-halles' => answer(
          AvailabilityStatus.available,
          offers: [desk(2000)],
          age: _staleBy,
        ),
        _ => answer(AvailabilityStatus.unsupported),
      };
    };
