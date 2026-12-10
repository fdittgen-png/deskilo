// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 slice 4 -- the searcher's seven outcomes (ADR 0055, decision 5) and its per-host bound, cancellation and
// incompleteness (decision 6).
import 'dart:async';

import 'package:deskilo/features/directory/application/availability_search.dart';
import 'package:deskilo/features/directory/domain/availability_answer.dart';
import 'package:deskilo/features/directory/domain/availability_outcome.dart';
import 'package:deskilo/features/directory/domain/offer_comparison.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:flutter_test/flutter_test.dart';

final now = DateTime.utc(2026, 12, 10, 9);

Offer offer({
  OfferCertainty certainty = OfferCertainty.indicative,
  DateTime? validUntil,
}) => Offer(
  source: 'https://a.example',
  terms: OfferTerms(
    currency: 'EUR',
    priceMinor: 2500,
    taxTreatment: PublicTaxTreatment.included,
    certainty: certainty,
    unit: OfferUnit.day,
    resource: 'desk',
    partySize: 1,
    eligibility: 'anyone',
    mandatoryFeesMinor: 0,
    validUntil: validUntil,
  ),
);

AvailabilityAnswer answer(
  AvailabilityStatus status, {
  List<Offer> offers = const [],
  Duration ttl = const Duration(minutes: 5),
}) => AvailabilityAnswer(
  status: status,
  checkedAt: now,
  expiresAt: now.add(ttl),
  timeZone: 'Europe/Paris',
  offers: offers,
);

PublicWorkspace host(String name) => PublicWorkspace(
  '00000000-0000-4000-8000-00000000000$name',
  'https://$name.example',
  'key-$name',
  const {},
);

void main() {
  group('the outcome of one host', () {
    test('a quoted, current price is available', () {
      expect(
        hostOutcomeOf(
          answer(
            AvailabilityStatus.available,
            offers: [
              offer(
                certainty: OfferCertainty.quoted,
                validUntil: now.add(const Duration(hours: 1)),
              ),
            ],
          ),
          now,
        ),
        HostOutcome.available,
      );
    });

    test('a published rate only is indicative', () {
      expect(
        hostOutcomeOf(
          answer(AvailabilityStatus.available, offers: [offer()]),
          now,
        ),
        HostOutcome.indicative,
      );
    });

    test(
      'a quote past its valid_until, or an answer past its expiry, is expired',
      () {
        expect(
          hostOutcomeOf(
            answer(
              AvailabilityStatus.available,
              offers: [
                offer(
                  certainty: OfferCertainty.quoted,
                  validUntil: now.subtract(const Duration(minutes: 1)),
                ),
              ],
            ),
            now,
          ),
          HostOutcome.expired,
        );
        expect(
          hostOutcomeOf(
            answer(
              AvailabilityStatus.available,
              offers: [offer()],
              ttl: Duration.zero,
            ),
            now,
          ),
          HostOutcome.expired,
        );
        expect(
          hostOutcomeOf(
            answer(AvailabilityStatus.unavailable, ttl: Duration.zero),
            now,
          ),
          HostOutcome.expired,
        );
      },
    );

    test(
      'unsupported and outside the bounds are unsupported, never unavailable',
      () {
        expect(
          hostOutcomeOf(answer(AvailabilityStatus.unsupported), now),
          HostOutcome.unsupported,
        );
        expect(
          hostOutcomeOf(answer(AvailabilityStatus.tooWide), now),
          HostOutcome.unsupported,
        );
        expect(
          hostOutcomeOf(const AvailabilityAnswer.notOffered(), now),
          HostOutcome.unsupported,
        );
      },
    );

    test('no answer, or asked too often, is unreachable', () {
      expect(hostOutcomeOf(null, now), HostOutcome.unreachable);
      expect(
        hostOutcomeOf(answer(AvailabilityStatus.rateLimited), now),
        HostOutcome.unreachable,
      );
    });

    test('a host that checked and has no room is unavailable', () {
      expect(
        hostOutcomeOf(answer(AvailabilityStatus.unavailable), now),
        HostOutcome.unavailable,
      );
    });
  });

  group('a search over several hosts', () {
    Future<AvailabilitySearchResult> search(
      List<PublicWorkspace> hosts,
      AvailabilityAsk ask, {
      Duration perHost = const Duration(seconds: 12),
      AvailabilitySearchCancel? cancel,
    }) => searchAvailability(
      hosts: hosts,
      from: now.add(const Duration(days: 1)),
      to: now.add(const Duration(days: 1, hours: 8)),
      resource: 'desk',
      partySize: 1,
      ask: ask,
      now: () => now,
      perHost: perHost,
      cancel: cancel,
    );

    test(
      'asks each host the same question and keeps each answer as its own',
      () async {
        final asked = <String, AvailabilityQuestion>{};
        final r = await search([host('a'), host('b')], (h, q) async {
          asked[h.source] = q;
          return h.source == 'https://a.example'
              ? answer(AvailabilityStatus.available, offers: [offer()])
              : answer(AvailabilityStatus.unavailable);
        });
        expect(asked.values.map((q) => q.resource).toSet(), {'desk'});
        expect(asked['https://a.example']!.workspaceId, host('a').id);
        expect(
          [for (final h in r.hosts) h.outcome],
          [HostOutcome.indicative, HostOutcome.unavailable],
        );
        expect(r.incomplete, isFalse);
        expect(r.offers, hasLength(1));
        expect(r.nothingAvailable, isFalse);
      },
    );

    test('a host slower than its bound is unreachable and the search incomplete; the others are kept', () async {
      final r = await search(
        [host('a'), host('b')],
        (h, q) => h.source == 'https://a.example'
            ? Future.value(answer(AvailabilityStatus.unavailable))
            : Completer<AvailabilityAnswer>().future,
        perHost: const Duration(milliseconds: 20),
      );
      expect(
        [for (final h in r.hosts) h.outcome],
        [HostOutcome.unavailable, HostOutcome.unreachable],
      );
      expect(r.incomplete, isTrue);
      expect(
        r.nothingAvailable,
        isTrue,
        reason: 'nothing found among those that answered -- but incomplete',
      );
    });

    test('a host that fails is unreachable, never unavailable', () async {
      final r = await search([
        host('a'),
      ], (h, q) => Future.error(StateError('offline')));
      expect(r.hosts.single.outcome, HostOutcome.unreachable);
      expect(r.incomplete, isTrue);
    });

    test(
      'cancelled, it returns what came back, the rest unreachable',
      () async {
        final cancel = AvailabilitySearchCancel();
        final pending = Completer<AvailabilityAnswer>();
        final running = search(
          [host('a'), host('b')],
          (h, q) => h.source == 'https://a.example'
              ? Future.value(
                  answer(AvailabilityStatus.available, offers: [offer()]),
                )
              : pending.future,
          cancel: cancel,
        );
        await Future<void>.delayed(Duration.zero);
        cancel.cancel();
        final r = await running;
        expect(
          [for (final h in r.hosts) h.outcome],
          [HostOutcome.indicative, HostOutcome.unreachable],
        );
        expect(r.incomplete, isTrue);
        expect(cancel.isCancelled, isTrue);
      },
    );
  });
}
