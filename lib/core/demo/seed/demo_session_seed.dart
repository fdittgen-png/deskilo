// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the rooms and the practitioners the Demo's reference business starts with: two rooms of two kinds and
// a retired one, and two practitioners, one of whom agreed to be shown on the public page. Nobody here is a real person.
import '../../../features/sessions/domain/session_products.dart';
import '../../../features/sessions/domain/session_resources.dart';

/// The rooms of the reference business.
const demoSessionRooms = <String, List<SessionRoom>>{
  'ws-1': [
    SessionRoom(id: 'demo-room-studio', name: 'Studio Lumière', kind: 'Studio', capacity: 14),
    SessionRoom(id: 'demo-room-cabin', name: 'Cabine 2', kind: 'Cabine'),
    SessionRoom(id: 'demo-room-old', name: 'Petit salon', kind: 'Studio', capacity: 6, retired: true),
  ],
};

/// The practitioners of the reference business.
const demoSessionPractitioners = <String, List<SessionPractitioner>>{
  'ws-1': [
    SessionPractitioner(
      id: 'demo-practitioner-ines',
      displayName: 'Inès Morel',
      publicLines: 'Yoga et respiration, depuis dix ans.',
      publicConsent: true,
      hours: [
        (weekday: 2, startMinute: 9 * 60, endMinute: 13 * 60),
        (weekday: 4, startMinute: 17 * 60, endMinute: 21 * 60),
      ],
    ),
    SessionPractitioner(id: 'demo-practitioner-tom', displayName: 'Tom Vidal'),
  ],
};

/// #3633 -- the passes and memberships the reference business sells: a pass of ten classes, a trial class, and a membership
/// of two classes a week (billed monthly), with an archived pass that is no longer sold.
const demoSessionProducts = <String, List<SessionProduct>>{
  'ws-1': [
    SessionProduct(
      id: 'demo-product-ten',
      kind: SessionProductKind.sessionPass,
      name: 'Carte 10 cours',
      sessions: 10,
      validityDays: 180,
      priceMinor: 12000,
      currency: 'EUR',
    ),
    SessionProduct(
      id: 'demo-product-trial',
      kind: SessionProductKind.trial,
      name: "Cours d'essai",
      sessions: 1,
      validityDays: 30,
      priceMinor: 1500,
      currency: 'EUR',
    ),
    SessionProduct(
      id: 'demo-product-membership',
      kind: SessionProductKind.membership,
      name: 'Deux cours par semaine',
      quotaPeriod: SessionQuotaPeriod.week,
      quota: 2,
      priceMinor: 5900,
      currency: 'EUR',
    ),
    SessionProduct(
      id: 'demo-product-five-old',
      kind: SessionProductKind.sessionPass,
      name: 'Carte 5 cours',
      sessions: 5,
      validityDays: 90,
      priceMinor: 6500,
      currency: 'EUR',
      active: false,
      revision: 2,
    ),
  ],
};
