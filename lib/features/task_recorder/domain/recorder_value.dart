// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the category values a recording keeps (safe_payload.dart's
// vocabulary) and the booking fields a step names, decoded once: the words
// switch on these names, never on the stored text.

/// A category value of a step that has words of its own. A value without
/// words, or one from a newer build, reads as [withheld].
enum RecorderValue {
  today('today'),
  tomorrow('tomorrow'),
  laterThisWeek('later_this_week'),
  later('later'),
  past('past'),
  fullDay('full_day'),
  morning('morning'),
  afternoon('afternoon'),
  hours('hours'),
  custom('custom'),
  plan('plan'),
  list('list'),
  day('day'),
  on('on'),
  off('off'),
  week('week'),
  month('month'),
  desk('desk'),
  room('room'),
  other('other'),
  self('self'),
  otherMember('other_member'),
  once('once'),
  series('series'),
  allBooked('all_booked'),
  partiallyBooked('partially_booked'),
  conflict('conflict'),
  policy('policy'),
  quota('quota'),
  permission('permission'),
  closed('closed'),
  offline('offline'),
  agenda('agenda'),
  timeline('timeline'),
  range('range'),
  previous('previous'),
  next('next'),
  mine('mine'),
  someoneElse('someone_else'),
  everyone('everyone'),
  conversation('conversation'),
  alert('alert'),
  decision('decision'),
  payment('payment'),
  invoice('invoice'),

  /// #5012 -- a project's dated work opened from the calendar.
  project('project'),
  accept('accept'),
  decline('decline'),
  owner('owner'),
  coOwner('co_owner'),
  admin('admin'),
  member('member'),
  created('created'),
  edited('edited'),
  renamed('renamed'),

  /// Withheld, without words of its own, or from a newer build.
  withheld('withheld');

  const RecorderValue(this.wire);

  /// The value as the recording stores it.
  final String wire;

  /// [raw] as this build reads it; a value it does not word is [withheld].
  static RecorderValue fromWire(String? raw) {
    for (final v in values) {
      if (v.wire == raw) return v;
    }
    return withheld;
  }
}

/// A booking field a step changed.
enum RecorderField {
  forWhom('for_whom'),
  repeat('repeat'),
  checkIn('check_in'),
  time('time'),
  accessories('accessories'),

  /// A field this build does not name: read as withheld.
  unknown('');

  const RecorderField(this.wire);

  /// The field as the recording stores it.
  final String wire;

  /// [raw] as this build reads it; a field it does not know is [unknown].
  static RecorderField fromWire(String? raw) {
    for (final f in values) {
      if (f != unknown && f.wire == raw) return f;
    }
    return unknown;
  }
}
