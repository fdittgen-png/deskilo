// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form for goods holds of sizes and colours while it is typed: which stored variant is ticked when values are
// chosen and let go, and what kind of code a typed, counted or pasted one is.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/scan/gs1.dart' show gtinValid;
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/presentation/stock_variants_draft.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

/// A dimension [id] with the values [labels], each its own id.
StockDimension _dimension(String id, List<String> labels) => StockDimension(
  id: id, revision: 1, name: id, active: true,
  values: [for (final l in labels) StockDimensionValue(id: l, label: l, active: true)],
);

/// The stored variant of [colour] in [size].
StockVariant _stored(String colour, String size, {bool active = true}) =>
    StockVariant(id: '$colour-$size', values: {'colour': colour, 'size': size}, priceCents: null, active: active, label: '', codes: const []);

/// The draft of an item with the [stored] variants.
VariantsDraft _draft(List<StockDimension> dimensions, [List<StockVariant> stored = const []]) =>
    VariantsDraft(DemoStockConfigCommands('ws-1'), 'ws-1', dimensions, stored, const AppFormat(locale: 'en', currencyCode: 'EUR'));

/// The line of the stored variant [id].
VariantRow _row(VariantsDraft draft, String id) => draft.rows.firstWhere((r) => r.id == id);

/// The names of the stored variants that are ticked.
Set<String> _ticked(VariantsDraft draft) => {for (final r in draft.rows) if (r.id != null && r.active) r.id!};

void main() {
  final colour = _dimension('colour', ['red', 'blue']), size = _dimension('size', ['m', 'l']);
  final all = [for (final c in ['red', 'blue']) for (final s in ['m', 'l']) _stored(c, s)];

  test('red off, M off, M on: the stored red in M stays off as long as red is off', () {
    final draft = _draft([colour, size], all)
      ..choose('colour', 'red', on: false)
      ..choose('size', 'm', on: false)
      ..choose('size', 'm', on: true);
    expect(_ticked(draft), {'blue-m', 'blue-l'});
    draft.choose('colour', 'red', on: true);
    expect(_ticked(draft), {'red-m', 'red-l', 'blue-m', 'blue-l'}, reason: 'now all its values are chosen again');
  });

  test('a tick set or taken by hand stays while other values come and go', () {
    final draft = _draft([colour, size], [...all.take(3), _stored('blue', 'l', active: false)]);
    _row(draft, 'red-m').active = false;
    _row(draft, 'blue-l').active = true;
    draft
      ..choose('size', 'xl', on: true)
      ..choose('size', 'xl', on: false);
    expect(_ticked(draft), {'red-l', 'blue-m', 'blue-l'});
    draft.choose('colour', 'red', on: false);
    expect(_ticked(draft), {'blue-m', 'blue-l'});
  });

  test('a further dimension leaves the ticks of the stored variants, and the rule holds after it', () {
    final cloth = _dimension('cloth', ['linen']);
    final draft = _draft([colour, size, cloth], all);
    _row(draft, 'red-m').active = false;
    draft.choose('cloth', 'linen', on: true);
    expect(_ticked(draft), {'red-l', 'blue-m', 'blue-l'});
    expect(draft.rows.where((r) => r.id == null), hasLength(4), reason: 'the four in linen are new');
    draft
      ..choose('colour', 'blue', on: false)
      ..choose('size', 'l', on: false)
      ..choose('size', 'l', on: true);
    expect(_ticked(draft), {'red-l'});
  });

  test('the dimensions read again after their own page change no tick', () async {
    final draft = _draft([colour, size], all)..choose('colour', 'red', on: false);
    _row(draft, 'blue-m').active = false;
    draft.dimensions = [colour, _dimension('size', ['m', 'l', 'xl'])];
    await draft.readDimensions();
    expect(_ticked(draft), {'blue-l'});
    // the Demo's own dimensions were read: the stored variants are none of their combinations and stay in the list
    expect(draft.rows.where((r) => r.id != null), hasLength(4));
  });

  test('an item with fewer variants than its values could make opens, also when these would be too many', () {
    final many = [for (var i = 0; i < 25; i++) '$i'];
    final draft = _draft([_dimension('colour', many), _dimension('size', many)], [for (final v in many) _stored(v, v)]);
    expect((draft.tooMany, draft.rows.length), (null, 25));
    expect(draft.validate(AppLocalizationsEn()), isEmpty, reason: 'its name or its price can still be changed');
    draft
      ..choose('colour', '0', on: false)
      ..choose('colour', '0', on: true);
    expect(draft.tooMany, 625, reason: 'whoever chooses values is told');
  });

  test('a typed code is a trade number when its check digit is right, else one of the business; one left alone keeps its kind', () {
    final draft = _draft([size], [
      const StockVariant(id: 'a', values: {'size': 'm'}, priceCents: null, active: true, label: '', codes: [StockCodeDraft(code: '4006381333931', kind: 'own')]),
    ]);
    expect(draft.rows.first.codes.single.kind, 'own', reason: 'nobody touched it');
    draft.choose('size', 'l', on: true);
    for (final (code, kind) in [('4006381333948', 'gtin'), ('4006381333949', 'own'), ('TS-009', 'own'), ('123', 'own')]) {
      draft.rows.last.code.text = code;
      expect(draft.rows.last.codes.single.kind, kind, reason: code);
    }
  });

  test('a trade number is counted up to the next one with a right check digit, and pasted ones are trade numbers', () {
    final draft = _draft([_dimension('size', ['s', 'm', 'l', 'xl'])]);
    for (final v in ['s', 'm', 'l', 'xl']) {
      draft.choose('size', v, on: true);
    }
    draft.rows[0].code.text = '4006381333931';
    draft.rows[2].code.text = '4006381333948';
    expect(draft.fill(VariantColumn.code), 2);
    expect([for (final r in draft.rows) r.codeText], ['4006381333931', '4006381333955', '4006381333948', '4006381333962']);
    expect(draft.rows.every((r) => gtinValid(r.codeText) && r.codes.single.kind == 'gtin'), isTrue);
    draft.paste('96385074\nA-1\n96385075', VariantColumn.code);
    expect([for (final r in draft.rows.take(3)) r.codes.single.kind], ['gtin', 'own', 'own']);
    // the last number of its length has no next one: an own code goes on from it
    draft.paste('99999995\n\n\n', VariantColumn.code);
    draft.rows[1].code.text = '';
    draft.fill(VariantColumn.code);
    expect((draft.rows[1].codeText, draft.rows[1].codes.single.kind), ('99999995-2', 'own'));
  });
}
