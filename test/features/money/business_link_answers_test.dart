// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server answers about a link, as the app reads it: every word it knows, and a failed read for any other.
import 'package:deskilo/features/money/domain/business_link.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

const _card = <String, Object?>{
  'legal_name': 'Atelier Plume',
  'street': 'Marktstr. 2',
  'postal_code': '20095',
  'city': 'Hamburg',
  'country_code': 'DE',
  'vat_id': 'DE987654321',
  'legal_id': 'HRB 2',
  'currency': 'EUR',
  'charges_vat': false,
};

MirrorOutcome _mirror(Map<String, Object?> answer) => mirrorOutcomeOf(JsonReader(answer));

void main() {
  final unreadable = throwsA(isA<JsonShapeException>());

  test('a decision says what became of the opposite link', () {
    expect(_mirror({'mirror': {'state': 'none'}}).state, MirrorState.none);
    for (final state in ['made', 'linked', 'asked']) {
      final m = _mirror({'mirror': {'state': state, 'link_id': 'l', 'record_id': 'r'}});
      expect((m.state.wire, m.linkId, m.recordId, m.reason), (state, 'l', 'r', null));
    }
    for (final reason in MirrorReason.values) {
      final m = _mirror({'mirror': {'state': 'not_made', 'reason': reason.wire}});
      expect((m.state, m.reason), (MirrorState.notMade, reason));
    }
  });

  test('an answer without it, with an unknown word or without its record is a failed read', () {
    expect(() => _mirror({'state': 'confirmed'}), unreadable);
    expect(() => _mirror({'mirror': {'state': 'later'}}), unreadable);
    expect(() => _mirror({'mirror': {'state': 'not_made', 'reason': 'mood'}}), unreadable);
    expect(() => _mirror({'mirror': {'state': 'made', 'link_id': 'l'}}), unreadable);
  });

  test('the record that fits comes with both names, and is null when none is named', () {
    expect(linkMatchOf(JsonReader(const {})), isNull);
    expect(
      linkMatchOf(JsonReader(const {'match': {'id': 's', 'name': 'Old name', 'business': 'Coworkonti'}})),
      (id: 's', name: 'Old name', business: 'Coworkonti'),
    );
    expect(() => linkMatchOf(JsonReader(const {'match': {'id': 's', 'name': 'Old name'}})), unreadable);
  });

  test('the card is read whole or not at all', () {
    expect(BusinessCard.fromJson(JsonReader(_card)).city, 'Hamburg');
    for (final key in _card.keys) {
      expect(() => BusinessCard.fromJson(JsonReader({..._card}..remove(key))), unreadable, reason: key);
    }
  });

  test('a record made from a code is read whole or not at all', () {
    const answer = {'record_id': 'r', 'link_id': 'l', 'state': 'requested', 'name': 'Atelier Plume', 'replayed': false};
    final read = NewLinkedRecord.fromJson(JsonReader(answer));
    expect((read.recordId, read.linkId, read.state), ('r', 'l', BillingPartyLinkState.requested));
    expect((read.name, read.replayed), ('Atelier Plume', false));
    for (final key in answer.keys) {
      expect(() => NewLinkedRecord.fromJson(JsonReader({...answer}..remove(key))), unreadable, reason: key);
    }
    expect(() => NewLinkedRecord.fromJson(JsonReader({...answer, 'state': 'later'})), unreadable);
  });

  test('a rental without a charge has none; a business without its list is a failed read', () {
    const rental = {'place': 'Salle', 'from': '2027-01-12T08:00:00Z', 'until': '2027-01-12T10:00:00Z', 'charge_cents': null, 'currency': 'EUR'};
    final read = LinkedRentals.fromJson(JsonReader(const {'link_id': 'l', 'business': 'Coworkonti', 'rentals': [rental]}));
    expect((read.rentals.single.place, read.rentals.single.chargeCents), ('Salle', null));
    expect(() => LinkedRentals.fromJson(JsonReader(const {'link_id': 'l', 'business': 'Coworkonti'})), unreadable);
  });
}
