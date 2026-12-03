// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the rooms and the practitioners the Demo's reference business starts with: two rooms of two kinds and
// a retired one, and two practitioners, one of whom agreed to be shown on the public page. Nobody here is a real person.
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
