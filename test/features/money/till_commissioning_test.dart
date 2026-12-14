// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4932 -- the till's commissioning as the readiness answers it: the state, what is missing for the business and each
// till, the exemption's date (and, for who may read it, its basis), the open TSE outages; an unknown state or reason is
// read as unknown, never as a known one; the owner's forms refuse what the server would; the refusals say what to do.
// A German receipt during an outage prints when it started.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/features/money/domain/counter_receipt_tse.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/presentation/till_tse_lines.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _en = AppLocalizationsEn();

const _kinds = [
  {'kind': 'release_certificate', 'scope': 'business', 'binds': 'release'},
  {'kind': 'installation', 'scope': 'till', 'binds': 'none'},
];

Map<String, Object?> _answer({
  Map<String, Object?>? commissioning,
  List<Object?> outages = const [],
  bool owner = true,
}) => {
  'country': 'FR',
  'fiscal_obligation': 'register_required',
  'ready': false,
  'operations': [
    {
      'operation': 'issue_receipt',
      'outcome': 'supported',
      'reason': '',
      'mandatory': true,
    },
  ],
  'commissioning': ?commissioning,
  'tills': [
    {
      'till_id': 't-2',
      'name': 'Caisse 2',
      'state': 'not_commissioned',
      'missing': [
        {
          'kind': 'installation',
          'scope': 'till',
          'reason': 'missing',
          'till_id': 't-2',
        },
      ],
    },
  ],
  'outages': outages,
  'owner': owner,
  'details': owner,
};

void main() {
  group('the readiness reads the commissioning', () {
    test('not commissioned: what is missing for the business and for each till, and the kinds the country names', () {
      final r = TillReadiness.fromJson(
        _answer(
          commissioning: {
            'state': 'not_commissioned',
            'exemption_lapsed_at': '2026-12-12T10:00:00Z',
            'missing': [
              {
                'kind': 'release_certificate',
                'scope': 'business',
                'reason': 'release_changed',
              },
            ],
            'kinds': _kinds,
          },
        ),
      );
      expect(r.commissioning.state, TillCommissioningState.notCommissioned);
      expect(r.commissioning.state.sells, isFalse);
      expect(
        r.commissioning.missing.single.reason,
        TillCommissioningReason.releaseChanged,
      );
      expect(r.commissioning.exemptionLapsedAt, DateTime.utc(2026, 12, 12, 10));
      expect(
        [
          for (final k in r.commissioning.kinds)
            '${k.kind}:${k.forTill}:${k.namesRelease}',
        ],
        ['release_certificate:false:true', 'installation:true:false'],
      );
      expect(r.tills.single.missing.single.kind, 'installation');
      expect(r.owner && r.details, isTrue);
      expect(r.unknownCountry, isFalse);
    });

    test('exempt: the date, and the basis only where the server sent it', () {
      final owner = TillReadiness.fromJson(
        _answer(
          commissioning: {
            'state': 'exempt',
            'exempt_until': '2026-12-20T00:00:00Z',
            'exemption_basis': 'audit booked',
          },
        ),
      );
      final cashier = TillReadiness.fromJson(
        _answer(
          commissioning: {
            'state': 'exempt',
            'exempt_until': '2026-12-20T00:00:00Z',
          },
          owner: false,
        ),
      );
      expect(owner.commissioning.state.sells, isTrue);
      expect(owner.commissioning.exemptionBasis, 'audit booked');
      expect(cashier.commissioning.exemptUntil, DateTime.utc(2026, 12, 20));
      expect(cashier.commissioning.exemptionBasis, isEmpty);
      expect(cashier.details, isFalse);
    });

    test('a state or a reason this build does not know is unknown, and sells nothing', () {
      final r = TillReadiness.fromJson(
        _answer(
          commissioning: {
            'state': 'pending_audit',
            'missing': [
              {'kind': 'x', 'scope': 'business', 'reason': 'revoked'},
            ],
          },
        ),
      );
      expect(r.commissioning.state, TillCommissioningState.unknown);
      expect(r.commissioning.state.sells, isFalse);
      expect(
        r.commissioning.missing.single.reason,
        TillCommissioningReason.unknown,
      );
    });

    test('while the commissioning only warns, a till whose operations are ready sells; enforced, or unknown, it does not', () {
      TillReadiness read(String mode) => TillReadiness.fromJson({
        ..._answer(commissioning: {'state': 'not_commissioned'}),
        'operations_ready': true,
        'mode': mode,
      });
      expect(read('warn').sells, isTrue);
      expect(read('enforce').sells, isFalse);
      expect(read('strict').mode, TillCommissioningMode.unknown);
      expect(read('strict').sells, isFalse);
      expect(TillReadiness.fromJson(_answer()).sells, isFalse);
    });

    test('a server before the commissioning answers none: nothing to show', () {
      final r = TillReadiness.fromJson(_answer());
      expect(r.commissioning.state, TillCommissioningState.notRequired);
      expect(r.commissioning.missing, isEmpty);
    });

    test('an open outage: when it started, when new sales stop, whether they have, until when the owner reopened', () {
      final r = TillReadiness.fromJson(
        _answer(
          outages: [
            {
              'outage_id': 'o-1',
              'till_id': 't-1',
              'started_at': '2026-12-10T08:00:00Z',
              'cutoff_at': '2026-12-12T08:00:00Z',
              'reopened_until': '2026-12-16T09:00:00Z',
              'blocked': false,
            },
          ],
        ),
      );
      final o = r.outages.single;
      expect(o.cutoffAt.difference(o.startedAt), const Duration(hours: 48));
      expect(o.blocked, isFalse);
      expect(o.reopenedUntil, DateTime.utc(2026, 12, 16, 9));
    });

    test('a country the registry does not name: each mandatory operation has no row', () {
      final r = TillReadiness.fromJson({
        'country': 'GB',
        'ready': false,
        'operations': [
          {
            'operation': 'issue_receipt',
            'outcome': 'unavailable',
            'reason': 'no_row',
          },
          {
            'operation': 'reconcile_tender',
            'outcome': 'unavailable',
            'reason': 'no_row',
          },
        ],
      });
      expect(r.unknownCountry, isTrue);
    });
  });

  group('the owner\'s forms refuse what the server would', () {
    const release = TillEvidenceKind(
      kind: 'release_certificate',
      scope: 'business',
      binds: 'release',
    );
    const install = TillEvidenceKind(
      kind: 'installation',
      scope: 'till',
      binds: 'none',
    );

    test('evidence names its kind, its till where it is a till\'s, its reference and the release it covers', () {
      expect(
        tillEvidenceProblems(
          kind: null,
          tillId: null,
          reference: '',
          release: '',
        ),
        {TillCommissioningField.kind, TillCommissioningField.reference},
      );
      expect(
        tillEvidenceProblems(
          kind: release,
          tillId: null,
          reference: 'NF525-1',
          release: ' ',
        ),
        {TillCommissioningField.release},
      );
      expect(
        tillEvidenceProblems(
          kind: install,
          tillId: null,
          reference: 'INST-1',
          release: '',
        ),
        {TillCommissioningField.till},
      );
      expect(
        tillEvidenceProblems(
          kind: install,
          tillId: 't-1',
          reference: 'INST-1',
          release: '',
        ),
        isEmpty,
      );
    });

    test('an exemption names its basis and an expiry still to come', () {
      final today = DateTime(2026, 12, 14);
      expect(
        tillExemptionProblems(basis: ' ', expiresOn: today, today: today),
        {TillCommissioningField.basis, TillCommissioningField.expiry},
      );
      expect(
        tillExemptionProblems(
          basis: 'audit booked',
          expiresOn: DateTime(2026, 12, 15),
          today: today,
        ),
        isEmpty,
      );
    });
  });

  group('the refusals say what to do', () {
    PostgrestException refused(String details) => PostgrestException(
      message: 'refused',
      code: DkCode.dkl01,
      details: details,
    );

    test('a till not commissioned, and a sale past the outage cutoff', () {
      expect(
        knownRefusalText(
          _en,
          refused(
            '{"reason": "not_commissioned", "operation": "open_session", "missing": []}',
          ),
        ),
        _en.refusalTillNotCommissioned,
      );
      expect(
        knownRefusalText(
          _en,
          refused(
            '{"reason": "tse_outage_cutoff", "operation": "issue_receipt"}',
          ),
        ),
        _en.refusalTillOutageCutoff,
      );
      expect(
        knownRefusalText(
          _en,
          refused('{"reason": "enforce_not_commissioned", "missing": []}'),
        ),
        _en.refusalTillEnforceRefused,
      );
    });

    test('another reason of the same code keeps the counter\'s words', () {
      expect(
        knownRefusalText(_en, refused('{"reason": "unavailable"}')),
        _en.refusalCounterUnsupported,
      );
    });
  });

  test('a German receipt made during an outage prints the failure and when the outage started', () {
    final tse = CounterReceiptTse.read({
      'state': 'failed',
      'failure': 'unreachable',
      'outage_started_at': '2026-12-10T08:00:00+00:00',
    })!;
    expect(tseReceiptLines(_en, tse), [
      _en.tillTseFailed,
      _en.tillTseOutageSince('2026-12-10T08:00:00+00:00'),
    ]);
  });
}
