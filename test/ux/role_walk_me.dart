// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The surfaces of a person's own space, across the businesses they belong to: their meetings and their own account.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/features/me/providers/me_providers.dart';

import 'role_walk_kit.dart';

const Walker _walker = (persona: DemoPersona.member, space: 'pezenas', signedIn: true);

/// The meetings of the seeded calendar and the first ones a person adds.
Future<List<String>> _meetings(RoleApp app) async {
  final meetings = app.app.read(meMeetingRepositoryProvider);
  final found = <String>[];
  for (var n = 1; n <= 4; n++) {
    try {
      final m = await meetings.read('demo-meeting-$n');
      found.add('${m.id} ${m.title} ${m.place} ${m.startsAt} ${m.cancelled}');
    } on Object {
      break;
    }
  }
  return found;
}

/// The person's own profile, as their forms show it.
Future<List<String>> _profile(RoleApp app) async {
  final me = await app.fixture.profiles.fetchMyProfile();
  return ['${me!.whatsapp} ${me.preferredLocale}'];
}

/// The seeded meeting the person organises.
Future<List<String>> _review(RoleApp app) async {
  final m = await app.app.read(meMeetingRepositoryProvider).read('demo-meeting-1');
  return [m.title, m.place, for (final g in m.guests) g.name];
}

/// The first people the person may invite.
Future<List<String>> _invitable(RoleApp app) async => [
  for (final p in (await app.app.read(meMeetingRepositoryProvider).invitable('')).take(3)) ...[p.name, ...p.spaces.take(1)],
];

/// What the role walks.
final meWalks = [
  SurfaceWalk(
    'a new meeting',
    row: 'lib/features/me/presentation/me_meeting_form.dart::showMeMeetingForm::showScopedFormSheet>_Times',
    page: '/me/calendar',
    taps: const ['me-calendar-new-meeting'],
    facts: (app) async => ['${app.fixture.seededAt.month}/${app.fixture.seededAt.day}/${app.fixture.seededAt.year}'],
    last: 'me-meeting-save',
    leave: 'form-sheet-cancel',
    type: const {'me-meeting-title': 'Not kept'},
    store: _meetings,
  ),
  const SurfaceWalk(
    'the guests of a new meeting',
    row: 'lib/features/me/presentation/me_meeting_guests.dart::MeMeetingGuests.build::showAppDialog>MeMeetingGuestSearch',
    page: '/me/calendar',
    taps: ['me-calendar-new-meeting', 'me-meeting-add-guests'],
    facts: _invitable,
    last: 'me-meeting-guest-search-close',
    leave: 'me-meeting-guest-search-close',
    store: _meetings,
  ),
  const SurfaceWalk(
    'a meeting set before',
    row: 'lib/features/me/presentation/me_meeting_sheet.dart::showMeMeetingSheet::showAppSheet>_MeMeetingSheet',
    page: '/me/calendar',
    taps: ['?calendar-week-2026-5-14', 'me-calendar-item-meeting:demo-meeting-1|me-calendar-desk-item-meeting:demo-meeting-1', '?me-calendar-date-open'],
    facts: _review,
    last: 'me-meeting-call-off',
    leave: 'back',
    store: _meetings,
  ),
  SurfaceWalk(
    'the question before a meeting is called off',
    row: 'lib/features/me/presentation/me_meeting_sheet.dart::_MeetingBody._actions::showAppDialog>-',
    page: '/me/calendar',
    taps: const ['?calendar-week-2026-5-14', 'me-calendar-item-meeting:demo-meeting-1|me-calendar-desk-item-meeting:demo-meeting-1', '?me-calendar-date-open', 'me-meeting-call-off'],
    facts: (app) async => ['Call'],
    last: 'me-meeting-call-off-sure',
    leave: 'me-meeting-call-off-keep',
    store: _meetings,
  ),
  SurfaceWalk(
    'the telephone number',
    row: 'lib/features/profile/presentation/widgets/account_settings_tiles.dart::accountSettingsTiles::showAppDialog>WhatsappDialog',
    page: '/me?tab=me',
    taps: const ['account-settings-tiles-whatsapp-title-profile'],
    facts: (app) async => [(await app.fixture.profiles.fetchMyProfile())!.whatsapp.substring(3)],
    last: 'text:Save',
    leave: 'text:Cancel',
    store: _profile,
  ),
];

/// Declares the tests of the role. They run from the test file of the same name, because the coverage test reads the table
/// above and a test file must not import another one.
void walkMe() => walkRole(
  'me',
  _walker,
  meWalks,
  writes: const [
    SurfaceWrite(
      'a meeting set is the same in the calendar',
      page: '/me/calendar',
      open: ['me-calendar-new-meeting'],
      type: {'me-meeting-title': 'Walk of the harbour', 'me-meeting-place': 'Quai de la Paix'},
      save: 'me-meeting-save',
      store: _meetings,
      listed: ['Walk of the harbour'],
      secondPage: '/me/calendar',
      reopen: ['me-calendar-item-meeting:{id}|me-calendar-desk-item-meeting:{id}', '?me-calendar-date-open'],
      detail: ['Walk of the harbour', 'Quai de la Paix'],
    ),
  ],
);
