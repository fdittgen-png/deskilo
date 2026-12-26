// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form for services sends after the person took a value somebody else had stored: that value stays, also where
// the form does not show it any more, and where another field holds something that cannot be read.
import 'package:deskilo/core/failure/moved_value.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/ui/moved_values.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/service_saved_values.dart';
import 'package:deskilo/features/money/presentation/widgets/service_form_values.dart';
import 'package:deskilo/features/money/presentation/widgets/service_moved_words.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show SupplyClass;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _format = AppFormat.fallback;

/// A public yoga class for 12.
const _yoga = ServiceItem(
  id: 's-1', workspaceId: 'ws-1', name: 'Yoga', priceCents: 1500, active: true, durationMinutes: 60, isPublic: true,
  session: ServiceSessionFacts(offeredAs: ServiceOffer.klass, usualCapacity: 12, delivery: ServiceDelivery.onSite),
  offerTerms: ServiceOfferTerms(unit: ServiceOfferUnit.month, resource: 'desk'),
);

/// An open form for the yoga, and what somebody else changed of it meanwhile.
class _Form {
  final held = ServiceFormValues(_yoga, supplyClass: SupplyClass.property);
  late final moved = MovedValues(put: (value) => held.put(value, _format), again: () {});

  /// Pumps the places of the three groups, as the form has them on the screen.
  Future<void> pump(WidgetTester tester) => tester.pumpWidget(Directionality(
    textDirection: TextDirection.ltr,
    child: MovedValuesScope(
      values: moved,
      words: (_) => (sentence: '', take: ''),
      child: const MovedValuePlace(
        columns: {...serviceSessionColumns, ...servicePromotionColumns, ...serviceOfferTermsColumns},
        child: SizedBox(),
      ),
    ),
  ));

  /// What a save of the form sends, with the [promotions] and the [sessions] on or off.
  Map<String, Object?> sent({bool promotions = true, bool sessions = true}) {
    final draft = held.draft(_format, promotions: promotions, sessions: sessions);
    return changedServiceValues(
      _yoga,
      ServiceChange(
        details: draft.details, session: draft.session, promotion: draft.promotion, told: moved.told, left: held.leftAlone(moved)),
    ).changed;
  }

  /// Somebody else stored [now] in [column]: the person is told and takes it.
  void take(String column, Object? now) {
    final value = MovedValue(column: column, now: now);
    moved
      ..refused([value])
      ..take(value);
  }
}

void main() {
  testWidgets('a value taken stays while another field of its group cannot be read and one more is taken', (tester) async {
    final form = _Form();
    await form.pump(tester);
    form.take('offer_unit', 'day');
    form.held.terms.party.text = 'many';
    form.take('offer_resource', 'room');
    expect(form.held.terms.terms(_format)?.unit, ServiceOfferUnit.day);
    expect(form.sent(), isEmpty);
  });

  testWidgets('a value taken that the form hides is left alone: how many come to a service that is no session any more', (tester) async {
    final form = _Form();
    await form.pump(tester);
    form.held.session.offer = null;
    form.take('usual_capacity', 20);
    expect(form.sent().containsKey('usual_capacity'), isFalse);
    expect(form.sent().containsKey('offered_as'), isTrue, reason: 'what the person changed is sent');
    form.held.session.offer = ServiceOffer.course;
    form.held.session.capacity.text = '25';
    expect(form.sent()['usual_capacity'], 25, reason: 'shown again and changed by hand');
  });

  testWidgets('a value kept is sent although the form hides it', (tester) async {
    final form = _Form();
    await form.pump(tester);
    form.held.session.offer = null;
    const value = MovedValue(column: 'usual_capacity', now: 20);
    form.moved
      ..refused([value])
      ..keep(value);
    final sent = form.sent();
    expect((sent.containsKey('usual_capacity'), sent['usual_capacity']), (true, null));
  });

  testWidgets('a promotion and a session taken are not sent while their functions are off', (tester) async {
    final form = _Form();
    await form.pump(tester);
    form
      ..take('promo_price_cents', 900)
      ..take('usual_capacity', 20);
    expect(form.sent(promotions: false, sessions: false), isEmpty);
    expect(form.sent(), isEmpty);
  });
}
