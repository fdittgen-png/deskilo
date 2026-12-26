// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An item is saved against what its form showed: only what differs is sent, with the value that was seen; a server from
// before that save gets the same columns written directly; and a refusal names what somebody else changed.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/data/supabase_commercial_terms_repository.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/service_saved_values.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _coffee = ServiceItem(
  id: 's1', workspaceId: 'ws', name: 'Coffee', priceCents: 450, active: true, vatRateId: 'r1',
  description: 'Black', durationMinutes: 30, categoryId: 'c1', category: 'Drinks', isPublic: true,
);

/// The row the server answers for [_coffee], with [values] in their columns.
Map<String, Object?> _row([Map<String, Object?> values = const {}]) =>
    {'id': 's1', 'workspace_id': 'ws', 'category': 'Drinks', ...serviceSavedValues(_coffee), ...values};

/// All the form for services sends of an item, changed or not.
ServiceChange _whole({int priceCents = 450}) => ServiceChange(
  name: 'Coffee', priceCents: priceCents, active: true, vatRateId: 'r1',
  supplyClass: _coffee.supplyClass, details: ServiceDetails.of(_coffee), session: _coffee.session, promotion: _coffee.promotion,
);

void main() {
  late List<({String way, Map<String, Object?> body})> sent;

  /// The repository against a server that answers each request with [answer].
  SupabaseCommercialTermsRepository answering((int, Object?) Function(String way) answer) {
    sent = [];
    final client = SupabaseClient('http://localhost:54321', 'anon', httpClient: MockClient((request) async {
      final way = '${request.method} ${request.url.pathSegments.last}';
      sent.add((way: way, body: (jsonDecode(request.body) as Map).cast()));
      final (status, body) = answer(way);
      return http.Response(jsonEncode(body), status, request: request, headers: {'content-type': 'application/json'});
    }));
    addTearDown(client.dispose);
    return SupabaseCommercialTermsRepository(client);
  }

  test('only the price differs: only the price is sent, with the one that was seen', () async {
    final repo = answering((_) => (200, _row({'price_cents': 480})));
    final saved = await repo.updateService(_coffee, _whole(priceCents: 480));
    expect(sent.single.way, 'POST save_service_v1');
    expect(sent.single.body['p_service_id'], 's1');
    expect(sent.single.body['p_seen'], {'price_cents': 450});
    expect(sent.single.body['p_changes'], {'price_cents': 480});
    expect(saved.priceCents, 480);
  });

  test('nothing differs: nothing is sent, and what was seen is the answer', () async {
    final repo = answering((_) => (500, null));
    expect(await repo.updateService(_coffee, _whole()), _coffee);
    expect(sent, isEmpty);
  });

  test('each word of an item is its own value, and an emptied one is sent as none', () {
    final values = changedServiceValues(_coffee, const ServiceChange(
      details: ServiceDetails(durationMinutes: 45, categoryId: 'c1', category: 'Drinks', isPublic: true),
    ));
    expect(values.seen, {'description': 'Black', 'duration_minutes': 30});
    expect(values.changed, {'description': null, 'duration_minutes': 45});
  });

  test('a category named without its record sends nothing', () {
    final typed = _coffee.copyWith(categoryId: '', category: 'Snacks');
    expect(changedServiceValues(typed, ServiceChange(details: ServiceDetails.of(typed))).changed, isEmpty);
  });

  test('what the person was told of counts as seen, and a value they took is left alone', () {
    const change = ServiceChange(name: 'Espresso', priceCents: 500, told: {'price_cents': 480}, left: {'name'});
    final values = changedServiceValues(_coffee, change);
    expect(values.seen, {'price_cents': 480});
    expect(values.changed, {'price_cents': 500});
  });

  test('a server without the function gets the direct write of the same columns', () async {
    final repo = answering((way) => way == 'POST save_service_v1'
        ? (404, {'code': PgCode.pgrstFunctionNotFound, 'message': 'not found'})
        : (200, _row({'price_cents': 480})));
    await repo.updateService(_coffee, _whole(priceCents: 480));
    expect([for (final s in sent) s.way], ['POST save_service_v1', 'PATCH services']);
    expect(sent.last.body, {'price_cents': 480});
  });

  test('a price changed in between is refused with its value now, when and by whom', () async {
    final repo = answering((_) => (400, {
      'code': DkCode.dk409,
      'message': 'the service was changed meanwhile',
      'details': jsonEncode({'reason': 'changed_meanwhile', 'fields': [
        {'field': 'price_cents', 'now': 480, 'changed_at': '2026-12-05T09:00:00+00:00', 'changed_by': 'Ada'},
        {'field': 'of_a_newer_server', 'now': 'x', 'label': 'X'},
      ]}),
    }));
    final refusal = await repo.updateService(_coffee, _whole(priceCents: 500)).then<Object?>((_) => null, onError: (Object e) => e);
    final [price, newer] = (refusal! as ServiceChangedMeanwhile).values;
    expect((price.column, price.seen, price.now, price.changedBy), ('price_cents', 450, 480, 'Ada'));
    expect(price.changedAt, DateTime.utc(2026, 12, 5, 9));
    expect((newer.column, newer.now, newer.label, newer.changedBy), ('of_a_newer_server', 'x', 'X', null));
  });

  test('a save whose answer was lost is the same request again, and one that was answered a new one', () async {
    var lost = true;
    final repo = answering((_) => lost ? (502, 'gateway') : (200, _row({'price_cents': 480})));
    await expectLater(repo.updateService(_coffee, _whole(priceCents: 480)), throwsA(anything));
    lost = false;
    await repo.updateService(_coffee, _whole(priceCents: 480));
    await repo.updateService(_coffee, _whole(priceCents: 480));
    final [first, again, next] = [for (final s in sent) s.body['p_request_id']];
    expect(again, first);
    expect(next, isNot(first));
  });

  test('the values are the ones the server saves, in its order', () {
    final sql = File('supabase/schema/functions/service_saved_columns.sql').readAsStringSync();
    final named = [for (final m in RegExp(r"'([a-z_]+)'").allMatches(sql.substring(sql.indexOf('array['))) ) m[1]];
    expect(serviceSavedColumns, named);
    expect(serviceSavedValues(_coffee).keys.toSet(), serviceSavedColumns.toSet());
  });

  test('values put on an item are the ones read from it', () {
    final values = {
      ...serviceSavedValues(_coffee), 'price_cents': 480, 'vat_rate_id': null, 'offered_as': 'class', 'usual_capacity': 8,
      'promo_price_cents': 300, 'promo_from': '2026-12-01',
    };
    expect(serviceSavedValues(serviceWithValues(_coffee, values)), values);
  });
}
