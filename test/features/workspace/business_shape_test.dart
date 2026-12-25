// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4407 -- one BusinessShape says whether a business has places, sells services or is a shop. A coworking space that
// switches places off by hand reads as a business without places on every setup step, as a practice whose kind keeps
// them off does, and the setup does not ask it about rooms.
import 'package:deskilo/features/workspace/domain/business_profile.dart';
import 'package:deskilo/features/workspace/domain/business_shape.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/setup_question.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/business_kind_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

BusinessShape _shape(Set<WorkspaceFeature> features, {bool kindOff = false, List<String> kinds = const ['coworking']}) =>
    BusinessShape.of(features: features, kindKeepsPlacesOff: kindOff, kinds: kinds);

void main() {
  group('the three sources, and which wins', () {
    test('places need the effective feature AND a kind that keeps them', () {
      expect(_shape({WorkspaceFeature.placeBooking}).places, isTrue);
      expect(_shape({}).places, isFalse, reason: 'switched off by hand: a coworking space reads as without places');
      expect(_shape({WorkspaceFeature.placeBooking}, kindOff: true).places, isFalse, reason: 'the kind keeps them off');
    });

    test('services follow the effective feature; a shop is any kind of the business', () {
      expect(_shape({WorkspaceFeature.services}).services, isTrue);
      expect(_shape({}).services, isFalse);
      expect(_shape({}, kinds: const ['coworking', 'shop']).shop, isTrue);
      expect(_shape({}, kinds: const ['practice']).shop, isFalse);
    });
  });

  test('the provider reads the shape from the features, the kind and the profile', () async {
    final container = ProviderContainer(
      overrides: [
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.placeBooking, WorkspaceFeature.services}),
        businessKindsProvider.overrideWith((ref) async => const []),
        businessProfileProvider.overrideWith((ref) async => const BusinessProfile(kind: 'shop')),
      ],
    );
    addTearDown(container.dispose);
    await container.read(businessProfileProvider.future);
    final shape = container.read(businessShapeProvider);
    expect((shape.places, shape.services, shape.shop), (true, true, true));
  });

  test('the setup asks about rooms only where places are booked, and about addresses in either case', () {
    List<String> asked({required bool places}) {
      final answers = SetupAnswers(places ? const {'books_places'} : const {});
      return [
        for (final q in shownSetupQuestions(
          answers: answers,
          opening: answers,
          stored: places ? const {WorkspaceFeature.placeBooking} : const {},
          kinds: const {KnownBusinessKind.coworking},
        ))
          q.id,
      ];
    }

    expect(asked(places: true), containsAll(<String>['several_rooms_or_sites', 'several_sites']));
    expect(asked(places: false), contains('several_sites'));
    expect(asked(places: false), isNot(contains('several_rooms_or_sites')), reason: 'switched off by hand');
  });
}
