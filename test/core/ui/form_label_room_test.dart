// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5228 -- an outlined field draws its floating label centred on its top
// border, half of it above the field. Fields stacked with no space between
// them (the purchasing delivery and order forms) put that label on the
// helper, counter or border of the field above. A form sheet now spaces its
// fields, and a gap is never smaller than the label needs at the person's
// text size: no label rectangle overlaps the field above it -- at rest,
// focused and with errors, on a phone and at the desk, at 1.0 and 2.0.
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _sizes = [Size(390, 844), Size(1440, 900)];
const _scales = [1.0, 2.0];

/// The fields of the audit, in their order: each key and its label.
const _fields = [
  ('day', 'Arrived on'),
  ('line', 'Coffee beans (6 to come)'),
  ('note', 'Note (optional)'),
  ('qty', 'Quantity to put away (kg)'),
  ('place', 'Place'),
  ('price', 'Unit price before VAT'),
  ('unit', 'Unit (e.g. box)'),
];

final _controllers = <String, TextEditingController>{};

TextEditingController _c(String key, String text) =>
    _controllers.putIfAbsent(key, () => TextEditingController(text: text));

List<Widget> _form({required bool errors}) => [
  AppTextField(
    key: const ValueKey('day'),
    controller: _c('day', '13/05/2026'),
    label: 'Arrived on',
    helper: 'Read as Wednesday, 13 May 2026',
  ),
  AppTextField(
    key: const ValueKey('line'),
    controller: _c('line', '6'),
    label: 'Coffee beans (6 to come)',
    error: errors ? 'More than is left to come.' : null,
  ),
  AppTextField(key: const ValueKey('note'), controller: _c('note', 'Left at the door'), label: 'Note (optional)', maxLength: 500),
  AppTextField(
    key: const ValueKey('qty'),
    controller: _c('qty', '2'),
    label: 'Quantity to put away (kg)',
    helper: 'Left empty: everything this delivery brings of this line.',
  ),
  // a raw dropdown, as the put-away's place still is: the sheet spaces it too
  DropdownButtonFormField<String>(
    key: const ValueKey('place'),
    initialValue: 'main',
    isExpanded: true,
    decoration: const InputDecoration(labelText: 'Place'),
    items: const [DropdownMenuItem(value: 'main', child: Text('MAIN · Main store'))],
    onChanged: (_) {},
  ),
  AppTextField(key: const ValueKey('price'), controller: _c('price', '12.50'), label: 'Unit price before VAT'),
  AppDropdownField<String>(
    key: const ValueKey('unit'),
    label: 'Unit (e.g. box)',
    value: 'kg',
    items: const [('kg', 'kg')],
    onChanged: (_) {},
    error: errors ? 'Choose the unit.' : null,
  ),
];

Future<void> _pump(WidgetTester tester, Size size, double scale, Widget body) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: Scaffold(body: body),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

AppFormSheet _sheet({bool errors = false}) => AppFormSheet(
  title: 'Delivery of 2026-0001',
  submitLabel: 'Record a delivery',
  submitKey: const ValueKey('submit'),
  onSubmit: () async => null,
  builder: (context, refresh) => _form(errors: errors),
);

/// The floating label of the field under [key], where the decorator paints
/// it once it floats: at three quarters of its size, centred on the top border
/// (InputDecorator's outlined floating position), so half of it above the field.
Rect _label(WidgetTester tester, String key, String label) {
  final field = tester.getRect(
    find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(InputDecorator)).first,
  );
  final size = tester.getSize(find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(label)).first);
  final height = size.height * 0.75;
  final top = field.top - height / 2 - 0.5;
  return Rect.fromLTWH(field.left, top, size.width * 0.75, height);
}

/// Every field's floating label clears the whole field above it: its box,
/// helper, counter and error.
void _expectNoOverlap(WidgetTester tester, String state) {
  for (var i = 1; i < _fields.length; i++) {
    final (aboveKey, _) = _fields[i - 1];
    final (key, label) = _fields[i];
    final above = tester.getRect(find.byKey(ValueKey(aboveKey)));
    final mine = _label(tester, key, label);
    expect(
      mine.top,
      greaterThanOrEqualTo(above.bottom),
      reason: '$state: "$label" ($mine) overlaps the field above it, $aboveKey ($above)',
    );
  }
}

void main() {
  tearDown(() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _controllers.clear();
  });

  test('the room grows with the text and a gap is never smaller', () {
    expect(spacedFields(const [Text('a'), Text('b')]), hasLength(3));
    expect(spacedFields(const [Text('a'), FormGap.small(), Text('b')]), hasLength(3));
    expect(spacedFields(const [Text('a'), SizedBox(height: 4), Text('b')]), hasLength(3));
  });

  testWidgets('control: fields stacked with no room do collide (what the audit saw)', (tester) async {
    await _pump(
      tester,
      _sizes.first,
      1,
      SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _form(errors: false)),
      ),
    );
    final above = tester.getRect(find.byKey(const ValueKey('day')));
    expect(_label(tester, 'line', 'Coffee beans (6 to come)').top, lessThan(above.bottom));
  });

  for (final size in _sizes) {
    for (final scale in _scales) {
      final at = '${size.width.toInt()} wide at ${scale}x';

      testWidgets('$at: no floating label lands on the field above, at rest and focused', (tester) async {
        await _pump(tester, size, scale, _sheet());
        _expectNoOverlap(tester, 'at rest');
        await tester.tap(find.descendant(of: find.byKey(const ValueKey('price')), matching: find.byType(TextField)));
        await tester.pumpAndSettle();
        _expectNoOverlap(tester, 'focused');
        expect(tester.takeException(), isNull);
      });

      testWidgets('$at: nor with an error under the fields', (tester) async {
        await _pump(tester, size, scale, _sheet(errors: true));
        expect(find.text('More than is left to come.'), findsOneWidget);
        _expectNoOverlap(tester, 'error');
        expect(tester.takeException(), isNull);
      });

      testWidgets('$at: a gap is at least what a floating label needs', (tester) async {
        await _pump(tester, size, scale, const Column(children: [FormGap.small(), FormGap(), FormGap.large()]));
        final context = tester.element(find.byType(Column));
        final room = floatingLabelRoom(context);
        for (final gap in tester.widgetList<SizedBox>(find.descendant(of: find.byType(FormGap), matching: find.byType(SizedBox)))) {
          expect(gap.height, greaterThanOrEqualTo(room));
        }
      });
    }
  }

  testWidgets('390 wide with the keyboard up: the footer stays in view', (tester) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    addTearDown(tester.view.resetViewInsets);
    await _pump(tester, _sizes.first, 1, _sheet());
    final submit = tester.getRect(find.byKey(const ValueKey('submit')));
    expect(submit.bottom, lessThanOrEqualTo(844 - 320));
    expect(submit.top, greaterThanOrEqualTo(0));
  });
}
