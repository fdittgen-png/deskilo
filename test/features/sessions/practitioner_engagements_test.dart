// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4352 -- the rules of a practitioner's engagements before they are sent, and the in-memory store that keeps them as the
// server does (1172): an engagement needs its link, ends after it starts and never meets another of the same kind, while
// two kinds run at once and one ended on a day meets nothing begun that day; a kind that names a supplier is blocked while
// the purchases are off; the reader's answer is read as the server writes it, an unknown kind kept as not stated; the
// store refuses a member or a supplier of another business and keeps nothing of a refused change.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/sessions/data/in_memory_practitioner_engagements.dart';
import 'package:deskilo/features/sessions/domain/practitioner_engagements.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

PractitionerEngagement _held(
  String id,
  EngagementKind kind,
  DateTime from, [
  DateTime? until,
]) => PractitionerEngagement(
  id: id,
  practitionerId: 'p',
  kind: kind,
  validFrom: from,
  validUntil: until,
);

Matcher _refused(String detail) => isA<PostgrestException>()
    .having((e) => e.code, 'code', DkCode.dko01)
    .having((e) => e.details, 'details', detail);

void main() {
  final jan = DateTime(2026);
  final jun = DateTime(2026, 6);

  group('engagementProblem', () {
    test('an employee needs a member and a contractor a supplier; the owner neither', () {
      expect(
        engagementProblem(
          EngagementDraft(kind: EngagementKind.employee, validFrom: jan),
        ),
        EngagementProblem.linkMissing,
      );
      expect(
        engagementProblem(
          EngagementDraft(kind: EngagementKind.contractor, validFrom: jan),
        ),
        EngagementProblem.linkMissing,
      );
      expect(
        engagementProblem(
          EngagementDraft(
            kind: EngagementKind.employee,
            validFrom: jan,
            memberId: 'm',
          ),
        ),
        isNull,
      );
      expect(
        engagementProblem(
          EngagementDraft(kind: EngagementKind.owner, validFrom: jan),
        ),
        isNull,
      );
    });

    test('an engagement ends after it starts', () {
      expect(
        engagementProblem(
          EngagementDraft(
            kind: EngagementKind.owner,
            validFrom: jun,
            validUntil: jan,
          ),
        ),
        EngagementProblem.endNotAfterStart,
      );
      expect(
        engagementProblem(
          EngagementDraft(
            kind: EngagementKind.owner,
            validFrom: jan,
            validUntil: jun,
          ),
        ),
        isNull,
      );
    });

    test('one kind never overlaps, two kinds run at once, an end and a start on one day do not meet', () {
      final held = [_held('e1', EngagementKind.owner, jan)];
      expect(
        engagementProblem(
          EngagementDraft(kind: EngagementKind.owner, validFrom: jun),
          held: held,
        ),
        EngagementProblem.overlap,
      );
      expect(
        engagementProblem(
          EngagementDraft(
            kind: EngagementKind.employee,
            validFrom: jun,
            memberId: 'm',
          ),
          held: held,
        ),
        isNull,
      );
      expect(
        engagementProblem(
          EngagementDraft(kind: EngagementKind.owner, validFrom: jun),
          held: held,
          ended: {'e1': jun},
        ),
        isNull,
      );
      expect(
        engagementProblem(
          EngagementDraft(kind: EngagementKind.owner, validFrom: jun),
          others: [EngagementDraft(kind: EngagementKind.owner, validFrom: jan)],
        ),
        EngagementProblem.overlap,
      );
    });
  });

  test(
    'a kind that names a supplier is blocked while the purchases are off',
    () {
      expect(
        engagementKindBlock(EngagementKind.contractor, purchasesOn: false),
        EngagementKindBlock.purchasesOff,
      );
      expect(
        engagementKindBlock(EngagementKind.supplied, purchasesOn: false),
        EngagementKindBlock.purchasesOff,
      );
      expect(
        engagementKindBlock(EngagementKind.employee, purchasesOn: false),
        isNull,
      );
      expect(
        engagementKindBlock(EngagementKind.contractor, purchasesOn: true),
        isNull,
      );
    },
  );

  test(
    'the reader\'s answer is read as written; an unknown kind is not stated',
    () {
      final e = PractitionerEngagement.fromJson(const {
        'id': 'e',
        'practitioner_id': 'p',
        'kind': 'employee',
        'valid_from': '2026-01-01',
        'valid_until': null,
        'member_id': 'm',
        'employment': {'employed': true},
      });
      expect(
        (e.kind, e.validFrom, e.validUntil, e.memberId, e.employed),
        (EngagementKind.employee, jan, null, 'm', true),
      );
      expect(e.runsOn(jun), isTrue);
      final odd = PractitionerEngagement.fromJson(const {
        'id': 'x',
        'practitioner_id': 'p',
        'kind': 'partner',
      });
      expect(
        (odd.kind, odd.kind.stated, odd.supplierId),
        (EngagementKind.unknown, false, null),
      );
    },
  );

  test(
    'the changes are sent ends first, each addition with its own link only',
    () {
      final changes = EngagementChanges(
        ended: {'e1': jun},
        added: [
          EngagementDraft(
            kind: EngagementKind.employee,
            validFrom: jun,
            memberId: 'm',
            supplierId: 's',
          ),
        ],
      );
      expect(changes.toJson(), [
        {'id': 'e1', 'valid_until': '2026-06-01'},
        {'kind': 'employee', 'valid_from': '2026-06-01', 'member_id': 'm'},
      ]);
    },
  );

  group('the in-memory store', () {
    InMemoryPractitionerEngagements store() => InMemoryPractitionerEngagements(
      members: (_) => {'m1'},
      suppliers: (_) => {'s1': 'Own studio'},
    );

    test(
      'takes the business\'s own member and supplier, two kinds at once',
      () async {
        final s = store()
          ..apply(
            'ws',
            'p',
            EngagementChanges(
              added: [
                EngagementDraft(
                  kind: EngagementKind.employee,
                  validFrom: jan,
                  memberId: 'm1',
                ),
                EngagementDraft(
                  kind: EngagementKind.contractor,
                  validFrom: jun,
                  supplierId: 's1',
                ),
              ],
            ),
          );
        final read = await s.engagements('ws', 'p');
        expect(
          [for (final e in read) e.kind],
          [EngagementKind.employee, EngagementKind.contractor],
        );
        expect(read.last.supplierName, 'Own studio');
      },
    );

    test('refuses another business\'s member or supplier, and keeps nothing of the change', () async {
      final s = store();
      expect(
        () => s.apply(
          'ws',
          'p',
          EngagementChanges(
            added: [
              EngagementDraft(kind: EngagementKind.owner, validFrom: jan),
              EngagementDraft(
                kind: EngagementKind.employee,
                validFrom: jan,
                memberId: 'elsewhere',
              ),
            ],
          ),
        ),
        throwsA(_refused('member_not_employee')),
      );
      expect(
        () => s.apply(
          'ws',
          'p',
          EngagementChanges(
            added: [
              EngagementDraft(
                kind: EngagementKind.supplied,
                validFrom: jan,
                supplierId: 'elsewhere',
              ),
            ],
          ),
        ),
        throwsA(_refused('supplier_elsewhere')),
      );
      expect(await s.engagements('ws', 'p'), isEmpty);
    });

    test(
      'ends one and begins the next on the same day; an overlap is refused',
      () async {
        final s = store()
          ..apply(
            'ws',
            'p',
            EngagementChanges(
              added: [
                EngagementDraft(kind: EngagementKind.owner, validFrom: jan),
              ],
            ),
          );
        final first = (await s.engagements('ws', 'p')).single;
        expect(
          () => s.apply(
            'ws',
            'p',
            EngagementChanges(
              added: [
                EngagementDraft(kind: EngagementKind.owner, validFrom: jun),
              ],
            ),
          ),
          throwsA(_refused('engagement_overlap')),
        );
        s.apply(
          'ws',
          'p',
          EngagementChanges(
            ended: {first.id: jun},
            added: [
              EngagementDraft(kind: EngagementKind.owner, validFrom: jun),
            ],
          ),
        );
        expect(
          [for (final e in await s.engagements('ws', 'p')) e.validUntil],
          [jun, null],
        );
      },
    );

    test(
      'the reader without the pay or the purchases right reads neither link',
      () async {
        final s = InMemoryPractitionerEngagements(pay: false, purchases: false)
          ..apply(
            'ws',
            'p',
            EngagementChanges(
              added: [
                EngagementDraft(
                  kind: EngagementKind.employee,
                  validFrom: jan,
                  memberId: 'm1',
                ),
                EngagementDraft(
                  kind: EngagementKind.contractor,
                  validFrom: jan,
                  supplierId: 's1',
                ),
              ],
            ),
          );
        final read = await s.engagements('ws', 'p');
        expect(
          [for (final e in read) (e.kind, e.memberId, e.supplierId)],
          [
            (EngagementKind.employee, null, null),
            (EngagementKind.contractor, null, null),
          ],
        );
      },
    );
  });
}
