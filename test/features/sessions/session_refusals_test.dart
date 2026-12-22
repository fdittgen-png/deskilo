// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4800 -- what the studio says when the server refuses a change of a room, a practitioner or a product: the reason of
// the unique index it hit (a name, or one practitioner per member), a rule of the server in its own words (DKO01, the
// detail naming which), and only an unknown failure as "It could not be saved".
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/features/sessions/application/session_product_commands.dart';
import 'package:deskilo/features/sessions/application/session_resource_commands.dart';
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/presentation/session_refusal_words.dart';
import 'package:deskilo/features/sessions/presentation/session_refused_text.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _en = AppLocalizationsEn();

class _Resources extends Fake implements SessionResourceRepository {
  _Resources(this.error);

  final Object error;

  @override
  Future<SessionPractitioner> savePractitioner(
    String workspaceId,
    PractitionerDraft draft, {
    String? id,
    int? expectedRevision,
  }) => Future.error(error);

  @override
  Future<SessionRoom> saveRoom(
    String workspaceId,
    RoomDraft room, {
    String? id,
    int? expectedRevision,
  }) => Future.error(error);
}

class _Products extends Fake implements SessionProductRepository {
  _Products(this.error);

  final Object error;

  @override
  Future<SessionProduct> saveProduct(
    String workspaceId,
    SessionProductDraft draft, {
    String? id,
    int? expectedRevision,
  }) => Future.error(error);
}

PostgrestException _unique(String index) => PostgrestException(
  code: PgCode.uniqueViolation,
  message: 'duplicate key value violates unique constraint "$index"',
);

PostgrestException _rule(String detail) => PostgrestException(
  code: DkCode.dko01,
  message: 'a rule of the session model',
  details: detail,
);

Future<String> _practitionerSays(Object error) async {
  final refused = await SessionResourceCommands(
    _Resources(error),
    FixedClock(DateTime.utc(2026, 5, 13)),
  ).savePractitioner('ws-1', const PractitionerDraft(displayName: 'Inès'));
  return sessionResourceRefusalText(
    _en,
    refused!,
    nameTaken: _en.sessionPractitionerNameTaken,
  );
}

void main() {
  setUpAll(registerSessionRefusals);

  group('a practitioner', () {
    test(
      'a member who is already a practitioner is said so, not "name taken"',
      () async {
        expect(
          await _practitionerSays(_unique('session_practitioners_one_member')),
          _en.sessionPractitionerMemberTaken,
        );
      },
    );

    test("another practitioner's name is said as such, not \"It could not be saved\"", () async {
      expect(
        await _practitionerSays(_unique('session_practitioners_name_key')),
        _en.sessionPractitionerNameTaken,
      );
    });

    test('a rule of the server is said in its own words: a service the practitioner does not give', () async {
      expect(
        await _practitionerSays(_rule('practitioner_service')),
        _en.refusalSessionPractitionerService,
      );
    });

    test('the consent rule is said in its own words', () async {
      expect(
        await _practitionerSays(_rule('consent_self_only')),
        _en.refusalSessionConsent,
      );
    });

    test('only an unknown failure is "It could not be saved"', () async {
      expect(
        await _practitionerSays(StateError('no connection')),
        _en.sessionSaveFailed,
      );
    });
  });

  test("a room's name another room has is said as the room's", () async {
    final refused = await SessionResourceCommands(
      _Resources(_unique('session_rooms_name_key')),
      FixedClock(DateTime.utc(2026, 5, 13)),
    ).saveRoom('ws-1', (name: 'Studio A', kind: '', capacity: 10, place: null));
    expect(
      sessionResourceRefusalText(
        _en,
        refused!,
        nameTaken: _en.sessionRoomNameTaken,
      ),
      _en.sessionRoomNameTaken,
    );
  });

  test('a product refused by a rule of the server is said in its words, not "It could not be saved"', () async {
    final refused =
        await SessionProductCommands(_Products(_rule('practitioner_service')))
            .save(
              'ws-1',
              const SessionProductDraft(
                kind: SessionProductKind.sessionPass,
                name: 'Ten classes',
                priceMinor: 9000,
                currency: 'EUR',
              ),
            );
    expect(refused!.reason, SessionProductRefusal.failed);
    expect(
      sessionProductRefusalText(_en, refused),
      _en.refusalSessionPractitionerService,
    );
  });

  test('a purchase whose buyer the invoice cannot name says what is missing, as the fields are labelled', () {
    registerSessionRefusals();
    final said = knownRefusalText(
      _en,
      const PostgrestException(message: 'x', code: DkCode.dko08, details: '{"reason": "buyer_incomplete", "missing": ["name", "country"]}'),
    );
    expect(said, 'The invoice still needs: name or company, Country.');
  });
}
