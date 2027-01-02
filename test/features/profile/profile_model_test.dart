// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Profile model round-trip (#223, status_text since #231) plus the
// normalization rules: WhatsApp (keep digits, fold a leading 00 into +,
// prepend +; blank clears) and the status line (trim + hard cap at
// StatusTextRules.maxLength; blank clears).
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/profile/domain/profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Profile.fromDb/toDb', () {
    test('round-trips a full row', () {
      final db = {
        'id': 'user-1',
        'display_name': 'Ada',
        'whatsapp': '+33612345678',
        'whatsapp_typed': '06 12 34 56 78',
        'status_text': 'In a call · back at 14:00',
        'address': '12 Rue des Halles, 34120 Pézenas',
        // 0069 — the two facts an e-invoice needs about the customer.
        'country_code': 'FR',
        'vat_id': 'FR12812345678',
        'last_seen_at': '2026-07-11T09:30:00.000Z',
        'never_seen': false,
        // 0668 (#3278) — a date column, a calendar day with no time.
        'birthday': '1990-04-12',
        'avatar_path': 'user-1/avatar',
        'privacy_accepted_version': '2026-08-30',
        'privacy_accepted_at': '2026-08-30T10:00:00.000Z',
      };
      final profile = Profile.fromDb(db);

      expect(profile.id, 'user-1');
      expect(profile.displayName, 'Ada');
      expect(profile.whatsapp, '+33612345678');
      expect(profile.statusText, 'In a call · back at 14:00');
      expect(profile.hasStatus, isTrue);
      expect(profile.address, '12 Rue des Halles, 34120 Pézenas');
      expect(profile.countryCode, 'FR');
      expect(profile.vatId, 'FR12812345678');
      expect(profile.lastSeenAt, DateTime.utc(2026, 7, 11, 9, 30));
      expect(profile.birthday, DateTime(1990, 4, 12));
      expect(profile.hasAvatar, isTrue);
      expect(profile.avatarPath, 'user-1/avatar');
      // #886 — the identity columns ride along, blank when absent.
      expect(profile.toDb(), {...PersonalInfo.fromDb(db).toDb(), ...db});
    });

    test(
      'tolerates a pre-0028/0029 row (columns absent) and null heartbeat',
      () {
        final profile = Profile.fromDb(const {
          'id': 'user-2',
          'display_name': 'Grace',
        });

        expect(profile.whatsapp, '');
        expect(profile.sharesWhatsapp, isFalse);
        expect(profile.countryCode, '', reason: 'pre-0069 rows carry none');
        expect(profile.vatId, '');
        expect(profile.statusText, '');
        expect(profile.hasStatus, isFalse);
        expect(profile.lastSeenAt, isNull);
        expect(profile.toDb()['last_seen_at'], isNull);
        expect(profile.birthday, isNull, reason: 'pre-0668 rows carry none');
        expect(profile.toDb()['birthday'], isNull);
      },
    );

    test('a birthday is kept, cleared and checked against the table\'s bounds',
        () {
      final p = const Profile(id: 'u').withBirthday(DateTime(1985, 2, 3));
      expect(p.birthday, DateTime(1985, 2, 3));
      expect(p.copyWith(displayName: 'X').birthday, DateTime(1985, 2, 3),
          reason: 'every other copy keeps the birthday');
      expect(p.withBirthday(null).birthday, isNull);
      expect(birthdayWire(DateTime(1985, 2, 3)), '1985-02-03');
      final today = DateTime(2026, 11, 3);
      expect(birthdayPlausible(DateTime(1900), today), isTrue);
      expect(birthdayPlausible(DateTime(1899, 12, 31), today), isFalse);
      expect(birthdayPlausible(today, today), isTrue);
      expect(birthdayPlausible(DateTime(2026, 11, 4), today), isFalse);
    });

    test('whatsappUri is the wa.me link without the +, null when unshared', () {
      const shared = Profile(id: 'u', whatsapp: '+33612345678');
      const unshared = Profile(id: 'u');

      expect(shared.whatsappUri, Uri.parse('https://wa.me/33612345678'));
      expect(unshared.whatsappUri, isNull);
    });
  });

  // #3650 — the stored number is read as an international number: a valid
  // one opens its chat, a legacy one that is not (a national number stored
  // with a + in front) is shown, flagged for correction, and opens nothing.
  group('the WhatsApp number, validated on read', () {
    test('a valid international number opens its chat, as typed beside it', () {
      const p = Profile(id: 'u', whatsapp: '+33612345678', whatsappTyped: '06 12 34 56 78');
      expect(p.whatsappEntry.e164, '+33612345678');
      expect(p.whatsappEntry.typed, '06 12 34 56 78');
      expect(p.whatsappNeedsCorrection, isFalse);
      expect(p.whatsappUri, Uri.parse('https://wa.me/33612345678'));
    });

    test('a legacy number that is not valid is shown, flagged, and opens nothing', () {
      const p = Profile(id: 'u', whatsapp: '+0612345678');
      expect(p.sharesWhatsapp, isTrue);
      expect(p.whatsappEntry.typed, '+0612345678');
      expect(p.whatsappNeedsCorrection, isTrue);
      expect(p.whatsappUri, isNull);
    });

    test('the typed form travels with the row', () {
      final p = Profile.fromDb({'id': 'u', 'whatsapp': '+33612345678', 'whatsapp_typed': '06 12 34 56 78'});
      expect(p.whatsappTyped, '06 12 34 56 78');
      expect(p.toDb()['whatsapp_typed'], '06 12 34 56 78');
    });
  });

  group('normalizeStatusText (#231)', () {
    test(
      'pins the 40-char cap the editor, normalizer and 0029 check share',
      () {
        expect(StatusTextRules.maxLength, 40);
      },
    );

    test('trims surrounding whitespace', () {
      expect(
        normalizeStatusText('  In a call · back at 14:00  '),
        'In a call · back at 14:00',
      );
    });

    test('hard-caps over-long input at exactly maxLength', () {
      final over = 'x' * (StatusTextRules.maxLength + 15);
      final capped = normalizeStatusText(over);

      expect(capped.length, StatusTextRules.maxLength);
      expect(capped, 'x' * StatusTextRules.maxLength);
      // At or under the cap passes through untouched.
      final exact = 'y' * StatusTextRules.maxLength;
      expect(normalizeStatusText(exact), exact);
    });

    test('caps by code points (Postgres char_length semantics), not '
        'UTF-16 units', () {
      // 25 astral-plane emoji = 25 code points but 50 UTF-16 units; the
      // 0029 check counts 25, so nothing may be cut off.
      final emoji = '\u{1F600}' * 25;
      expect(normalizeStatusText(emoji), emoji);
      // 45 of them exceed the cap by code points → exactly 40 survive.
      expect(
        normalizeStatusText('\u{1F600}' * 45),
        '\u{1F600}' * StatusTextRules.maxLength,
      );
    });

    test('blank input normalizes to empty (clears)', () {
      expect(normalizeStatusText(''), '');
      expect(normalizeStatusText('   '), '');
    });
  });
}
