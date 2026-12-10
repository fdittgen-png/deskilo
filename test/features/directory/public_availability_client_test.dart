// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 slice 3 -- the client of directory.availability.read. The host's side is pinned by
// supabase/tests/database/743_public_availability_read.sql; these answers have its shape.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/public_network/data/public_network_client.dart';
import 'package:deskilo/core/public_network/public_network_codec.dart';
import 'package:deskilo/core/public_network/public_network_negotiator.dart';
import 'package:deskilo/features/directory/data/public_availability_client.dart';
import 'package:deskilo/features/directory/domain/availability_answer.dart';
import 'package:deskilo/features/directory/domain/offer_comparison.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const origin = 'https://host.example';
const key = 'sb_publishable_host_test_key';

final question = AvailabilityQuestion(
  workspaceId: '00000000-0000-4000-8000-000000002833',
  from: DateTime.utc(2026, 12, 11, 8),
  to: DateTime.utc(2026, 12, 11, 16),
  resource: 'desk',
  partySize: 1,
);

const deskOffer = {
  'name': 'Day desk',
  'amount_minor': 2500,
  'currency': 'EUR',
  'tax_treatment': 'none',
  'certainty': 'indicative',
  'unit': 'day',
  'resource': 'desk',
  'party_size': 1,
  'eligibility': 'anyone',
  'fees_minor': 0,
};

Map<String, Object?> answer(
  String status, {
  Map<String, Object?> extra = const {},
}) => {
  'status': status,
  'checked_at': '2026-12-10T09:00:00+00:00',
  'expires_at': '2026-12-10T09:05:00+00:00',
  'time_zone': 'Europe/Paris',
  ...extra,
};

Map<String, dynamic> descriptor() =>
    (jsonDecode(
          File('test/fixtures/public_network/descriptor_current.json')
              .readAsStringSync(),
        ) as Map<String, dynamic>)['descriptor']
        as Map<String, dynamic>;

void main() {
  group('readAvailabilityAnswer', () {
    test('an available answer carries its offers under their terms, from their host', () {
      final a = readAvailabilityAnswer(
        answer(
          'available',
          extra: {
            'not_checked': ['opening_hours', 'quota'],
            'offers': [deskOffer],
          },
        ),
        source: origin,
      );
      expect(a.status, AvailabilityStatus.available);
      expect(a.timeZone, 'Europe/Paris');
      expect(a.expiresAt!.difference(a.checkedAt!), const Duration(minutes: 5));
      expect(a.notChecked, ['opening_hours', 'quota']);
      final offer = a.offers.single;
      expect(offer.source, origin);
      expect(offer.terms.priceMinor, 2500);
      expect(offer.terms.unit, OfferUnit.day);
      expect(offer.terms.certainty, OfferCertainty.indicative);
      expect(offer.terms.taxTreatment, PublicTaxTreatment.none);
      expect(offer.terms.mandatoryFeesMinor, 0);
    });

    test('each status is its own, and only available carries offers', () {
      for (final (wire, status) in [
        ('unavailable', AvailabilityStatus.unavailable),
        ('unsupported', AvailabilityStatus.unsupported),
        ('too_wide', AvailabilityStatus.tooWide),
      ]) {
        final a = readAvailabilityAnswer(
          answer(
            wire,
            extra: {
              'offers': [deskOffer],
            },
          ),
          source: origin,
        );
        expect(a.status, status, reason: wire);
        expect(a.offers, isEmpty, reason: wire);
      }
    });

    test('rate limited says when to ask again', () {
      final a = readAvailabilityAnswer(
        answer('rate_limited', extra: {'retry_after': 17}),
        source: origin,
      );
      expect(a.status, AvailabilityStatus.rateLimited);
      expect(a.retryAfter, const Duration(seconds: 17));
    });

    test('an answer past its host expiry is expired', () {
      final a = readAvailabilityAnswer(answer('available'), source: origin);
      expect(a.expiredAt(DateTime.utc(2026, 12, 10, 9, 4)), isFalse);
      expect(a.expiredAt(DateTime.utc(2026, 12, 10, 9, 5)), isTrue);
    });

    test('a status this version does not know, or a term it must understand, is refused', () {
      expect(
        () => readAvailabilityAnswer(answer('maybe'), source: origin),
        throwsA(isA<PublicContractRefusal>()),
      );
      expect(
        () => readAvailabilityAnswer(
          answer(
            'available',
            extra: {
              'must_understand': ['deposit'],
            },
          ),
          source: origin,
        ),
        throwsA(isA<PublicContractRefusal>()),
      );
    });

    test('an offer it cannot honour is dropped, the others stay', () {
      final a = readAvailabilityAnswer(
        answer(
          'available',
          extra: {
            'offers': [
              {...deskOffer, 'currency': 'euro'},
              deskOffer,
            ],
          },
        ),
        source: origin,
      );
      expect(a.offers, hasLength(1));
    });
  });

  group('PublicAvailabilityClient', () {
    late List<http.Request> seen;
    late Map<String, dynamic> served;
    late http.Response Function() read;

    MockClient transport() => MockClient((r) async {
      seen.add(r);
      final res = r.url.path.endsWith('/public_network_descriptor')
          ? http.Response(jsonEncode(served), 200)
          : read();
      return http.Response(
        res.body,
        res.statusCode,
        headers: {'content-type': 'application/json'},
        request: r,
      );
    });

    PublicAvailabilityClient client() => PublicAvailabilityClient(
      transport: transport,
      negotiator: PublicNetworkNegotiator(transport: transport),
    );

    setUp(() {
      seen = [];
      served = descriptor();
      read = () => http.Response(
        jsonEncode(
          answer(
            'available',
            extra: {
              'offers': [deskOffer],
            },
          ),
        ),
        200,
      );
    });

    test(
      'asks the read anonymously, with the question as its parameters',
      () async {
        final a = await client().read(origin, key, question);
        expect(a.status, AvailabilityStatus.available);
        final call = seen.singleWhere(
          (r) => r.url.path == '/rest/v1/rpc/public_availability_read',
        );
        expect(call.headers['authorization'], 'Bearer $key');
        expect(jsonDecode(call.body), {
          'p_workspace': question.workspaceId,
          'p_from': '2026-12-11T08:00:00.000Z',
          'p_to': '2026-12-11T16:00:00.000Z',
          'p_resource': 'desk',
          'p_party_size': 1,
        });
      },
    );

    test('the descriptor publishes the bounds the host applies', () {
      final profile = readPublicDescriptor(served) as PublicNegotiatingServer;
      expect(profile.offers['directory.availability.read']!.limits, {
        'max_interval_days': 31,
        'answer_ttl_seconds': 300,
        'reads_per_minute': 20,
        'business_reads_per_minute': 600,
      });
    });

    test('a host whose descriptor does not offer the read is unsupported, never asked', () async {
      served['operations'] = [
        for (final o in served['operations'] as List)
          if ((o as Map)['id'] != 'directory.availability.read') o,
      ];
      final a = await client().read(origin, key, question);
      expect(a.status, AvailabilityStatus.unsupported);
      expect(
        seen.where((r) => r.url.path.endsWith('/public_availability_read')),
        isEmpty,
      );
    });

    test(
      'a host without the function is unsupported, never unavailable',
      () async {
        read = () => http.Response(
          jsonEncode({
            'code': PgCode.pgrstFunctionNotFound,
            'message': 'Could not find the function',
          }),
          404,
        );
        final a = await client().read(origin, key, question);
        expect(a.status, AvailabilityStatus.unsupported);
      },
    );

    test(
      'a host that cannot be reached is not an answer: the searcher reports it',
      () async {
        final unreachable = PublicAvailabilityClient(
          transport: () =>
              MockClient((_) async => throw const SocketException('offline')),
        );
        await expectLater(
          unreachable.read(origin, key, question),
          throwsA(
            isA<PublicActionRefusal>().having(
              (r) => r.reason,
              'reason',
              PublicRefusalReason.unreachable,
            ),
          ),
        );
      },
    );
  });
}
