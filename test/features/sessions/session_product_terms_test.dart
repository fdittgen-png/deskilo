// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4799 -- the terms of the one catalogue (1116) read into a studio product, one row per shape: a share membership and a
// pass valid for months, for the calendar month or without end are read with their terms, named as they are, and kept
// out of the studio's sheet (saving them from it would write terms they do not have); a plain pass and a fixed quota
// stay editable here.
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:deskilo/features/sessions/presentation/session_product_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _row(Map<String, Object?> over) => {
  'id': 'p1',
  'kind': 'session_pass',
  'name': 'A product',
  'sessions': 10,
  'validity_days': 180,
  'price_minor': 12000,
  'currency': 'EUR',
  'active': true,
  'revision': 3,
  ...over,
};

String _terms(SessionProduct p, AppLocalizations l10n) => sessionProductTerms(
  l10n,
  kind: p.kind,
  sessions: p.sessions,
  validityDays: p.validityDays,
  quotaPeriod: p.quotaPeriod,
  quota: p.quota,
  share: p.sharePct == null ? null : '${p.sharePct} %',
  validityRule: p.validityRule,
  validityMonths: p.validityMonths,
);

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  test(
    'a plain pass and a fixed quota are read as before and stay editable here',
    () {
      final pass = SessionProduct.fromRow(_row({}))!;
      expect(
        (pass.validityRule, pass.unit, pass.feeRule, pass.editableHere),
        ('days', 'session', 'price', true),
      );
      expect(_terms(pass, l10n), '10 sessions, valid 180 days');
      final quota = SessionProduct.fromRow(
        _row({
          'kind': 'membership',
          'sessions': null,
          'validity_days': null,
          'quota_period': 'week',
          'quota': 2,
        }),
      )!;
      expect(quota.editableHere, isTrue);
      expect(
        _terms(quota, l10n),
        sessionProductTerms(
          l10n,
          kind: SessionProductKind.membership,
          quotaPeriod: SessionQuotaPeriod.week,
          quota: 2,
        ),
      );
    },
  );

  test('a share membership is read with its share, named by it, and edited in the catalogue', () {
    final share = SessionProduct.fromRow(
      _row({
        'kind': 'membership',
        'sessions': null,
        'validity_days': null,
        'quota_period': 'month',
        'quota': null,
        'quota_basis': 'share',
        'share_pct': 40,
        'fee_rule': 'share_band',
        'unit': 'half_day',
        'validity_rule': 'none',
      }),
    )!;
    expect(
      (share.sharePct, share.quota, share.editableHere),
      (40, null, false),
    );
    expect(
      _terms(share, l10n),
      l10n.useCatalogueShare('40 %'),
      reason: 'never "Unlimited"',
    );
  });

  test('a pass valid for months, for the calendar month or without end is named so, and edited in the catalogue', () {
    final months = SessionProduct.fromRow(
      _row({
        'validity_days': null,
        'validity_rule': 'months',
        'validity_months': 6,
      }),
    )!;
    expect((months.validityMonths, months.editableHere), (6, false));
    expect(
      _terms(months, l10n),
      l10n.labelWithValue(
        l10n.priceUnitSessions(10),
        l10n.useCatalogueValidMonths(6),
      ),
      reason: 'never "valid 0 days"',
    );
    final calendar = SessionProduct.fromRow(
      _row({'validity_days': null, 'validity_rule': 'calendar_month'}),
    )!;
    expect(calendar.editableHere, isFalse);
    expect(
      _terms(calendar, l10n),
      l10n.labelWithValue(
        l10n.priceUnitSessions(10),
        l10n.useCatalogueValidMonth,
      ),
    );
    final none = SessionProduct.fromRow(
      _row({'validity_days': null, 'validity_rule': 'none'}),
    )!;
    expect(
      _terms(none, l10n),
      l10n.labelWithValue(l10n.priceUnitSessions(10), l10n.useCatalogueNoEnd),
    );
  });

  test('a product priced by its rule lines, or counted in another unit, is edited in the catalogue', () {
    expect(
      SessionProduct.fromRow(_row({'fee_rule': 'rule'}))!.editableHere,
      isFalse,
    );
    expect(
      SessionProduct.fromRow(_row({'unit': 'half_day'}))!.editableHere,
      isFalse,
    );
  });
}
