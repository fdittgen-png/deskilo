// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4803 -- the studio forms take no business value of their own. A new product starts from the business's catalogue (its first
// active pass, its first active membership with a quota), or empty; a new timetable entry starts when the business's working
// day starts; the weeks-ahead and room bounds are the named limits the server checks.
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/presentation/session_timetable_course_fields.dart';
import 'package:deskilo/features/sessions/presentation/session_timetable_fields.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

SessionProduct _product(String id, SessionProductKind kind, {int? sessions, int? validity, int? quota, bool active = true}) => SessionProduct(
  id: id,
  kind: kind,
  name: id,
  priceMinor: 1000,
  currency: 'EUR',
  sessions: sessions,
  validityDays: validity,
  quota: quota,
  quotaPeriod: quota == null ? null : SessionQuotaPeriod.week,
  active: active,
);

void main() {
  test('a new product starts from the first active pass and membership of the catalogue', () {
    final like = SessionProductRules.like([
      _product('archived pass', SessionProductKind.sessionPass, sessions: 20, validity: 365, active: false),
      _product('pass', SessionProductKind.sessionPass, sessions: 8, validity: 90),
      _product('unlimited', SessionProductKind.membership),
      _product('weekly', SessionProductKind.membership, quota: 3),
    ]);
    expect(like, (sessions: 8, validityDays: 90, quota: 3));
  });

  test('a business with no product yet starts with nothing: the sheet asks', () {
    expect(SessionProductRules.like(const []), (sessions: null, validityDays: null, quota: null));
  });

  test('a new timetable entry starts when the working day starts; an entry held keeps its own time', () {
    final today = DateTime(2026, 12, 15);
    final course = TimetableCourseDraft(currency: 'EUR', locale: 'en');
    expect(TimetableSheetDraft.of(null, today, dayStartMinute: 7 * 60 + 30, course: course).startMinute, 7 * 60 + 30);
    expect(TimetableSheetDraft.of(null, today, dayStartMinute: 10 * 60, course: course).weekday, today.weekday);
  });

  test('the bounds are the server\'s, named once, and said with their numbers', () {
    expect((TimetableLimits.minWeeksAhead, TimetableLimits.maxWeeksAhead), (1, 52), reason: 'generate_weeks_ahead between 1 and 52 (1074)');
    expect(SessionResourceLimits.minCapacity, 1, reason: 'session_rooms.capacity between 1 and 1000, default 1 (1065)');
    expect(AppLocalizationsEn().sessionTimetableWeeksRange('1', '52'), 'From 1 to 52 weeks.');
  });
}
