// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server answers about a customer's codes, read into its types: a code, a meaning, and each refusal.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/data/supabase_customer_item_codes.dart';
import 'package:deskilo/features/money/domain/customer_item_code.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The refusal the server raises with [code] and [details].
CustomerCodeFailure? _refusal(String code, [String? details]) =>
    customerCodeFailureOf(PostgrestException(message: 'refused', code: code, details: details), code: 'A-1');

void main() {
  test('each refusal has its type, and another error stays what it is', () {
    expect(_refusal(DkCode.dkn01), isA<CustomerCodesDenied>());
    expect(_refusal(DkCode.dkg01), isA<CustomerCodesOff>());
    expect(_refusal(DkCode.dkg04), isA<CustomerCodeGone>());
    expect(_refusal(DkCode.dkg10), isA<CustomerCodeStale>());
    expect(_refusal(PgCode.queryCanceled), isNull);
    final twice = _refusal(DkCode.dkg11, '{"field": "preferred", "reason": "preferred_twice"}')! as CustomerCodeRefused;
    expect((twice.field, twice.reason), ('preferred', CustomerCodeReason.preferredTwice));
    final alone = _refusal(DkCode.dkg11, '{"field": "per_unit", "reason": "needs_preferred"}')! as CustomerCodeRefused;
    expect((alone.field, alone.reason), ('per_unit', CustomerCodeReason.needsPreferred));
    expect((_refusal(DkCode.dkg11, 'no facts')! as CustomerCodeRefused).reason, CustomerCodeReason.unknown);
  });

  test('a code of two articles names both, with the unit and the variant of each', () {
    final both = _refusal(
      DkCode.dkg11,
      '{"field":"code","reason":"code_duplicate","articles":[{"item_id":"i1","name":"Beans"},'
          '{"item_id":"i2","name":"Mugs","variant_id":"v1","variant":"blue","unit":"box"}]}',
    )! as CustomerCodeAmbiguous;
    expect([for (final a in both.articles) (a.article.name, a.variant?.label, a.unit)], [
      ('Beans', null, null),
      ('Mugs', 'blue', 'box'),
    ]);
  });

  test('a stored code and a meaning are read whole', () {
    final code = CustomerItemCode.fromJson(const {
      'id': 'c1', 'customer': {'id': 'm1', 'name': 'Atelier Lumi'},
      'item': {'id': 'i1', 'name': 'Mugs', 'unit': 'piece', 'active': true}, 'variant': null, 'unit': 'box',
      'code': '4711', 'kind': 'barcode', 'preferred': true, 'active': false, 'revision': 3,
    });
    expect((code.customerName, code.article.name, code.unit, code.preferred, code.active, code.revision), (
      'Atelier Lumi', 'Mugs', 'box', true, false, 3,
    ));
    final nothing = CodeMeaning.fromJson(const {'kind': 'unknown', 'matched_by': null, 'code': 'x'});
    expect((nothing.article, nothing.matchedBy), (null, null));
  });

  test('a code asked for on each unit is read and sent; an answer without the key means no', () {
    const row = {
      'id': 'c1', 'customer': {'id': 'm1', 'name': 'Atelier Lumi'},
      'item': {'id': 'i1', 'name': 'Mugs', 'unit': 'piece', 'active': true},
      'code': '4711', 'kind': 'barcode', 'preferred': true, 'active': true, 'revision': 3,
    };
    expect(CustomerItemCode.fromJson(row).perUnit, isFalse);
    expect(CustomerItemCode.fromJson(const {...row, 'per_unit': true}).perUnit, isTrue);
    expect(const CustomerItemCodeDraft(customerId: 'm1', perUnit: true).toJson()['per_unit'], isTrue);
    expect(const CustomerItemCodeDraft(customerId: 'm1', perUnit: false).toJson()['per_unit'], isFalse);
  });

  test('stopping a code sends only that; a whole code says "no variant" and "no unit" too', () {
    expect(const CustomerItemCodeDraft.use(active: false).toJson(), {'active': false});
    expect(const CustomerItemCodeDraft(customerId: 'm1', itemId: 'i1', code: 'x').toJson(), {
      'customer_id': 'm1', 'item_id': 'i1', 'variant_id': null, 'unit': null, 'code': 'x',
    });
  });
}
