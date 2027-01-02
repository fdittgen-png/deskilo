// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which pages a visitor to a made-up business may open, over every route of the app; and what they are told on a page they may not.
import 'package:deskilo/app/closed_page_notice.dart';
import 'package:deskilo/app/route_access.dart' show RouteRefusal, isOpenToVisitors;
import 'package:deskilo/app/route_classes.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/looking_around/look_refusals.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  test('the pages of a business are open, those of an account, of the operator and of another way in are not', () {
    for (final rule in routeRules) {
      final open = isOpenToVisitors(rule.pattern);
      switch (rule.kind) {
        case RouteClass.workspace:
          expect(open, rule.pattern != '/payment-config', reason: rule.pattern);
        case RouteClass.operator:
          expect(open, isFalse, reason: rule.pattern);
        case RouteClass.publicEntry:
          expect(open, rule.pattern == '/help', reason: rule.pattern);
        case RouteClass.nativeAccount || RouteClass.unknown:
          expect(open, !isPersonalLayer(rule.pattern), reason: rule.pattern);
      }
    }
    expect([for (final path in ['/me', '/look', '/discover', '/privacy', '/auth']) isOpenToVisitors(path)], everyElement(isFalse));
  });

  test('a visitor is told that it is an example: on a closed page, and where a function would have written', () {
    final l10n = AppLocalizationsEn();
    expect(
      closedPageText(l10n, (reason: RouteRefusal.notForVisitors, feature: null), business: 'Mill', askOwner: false),
      l10n.lookRefusedOnly,
    );
    expect(
      lookRefusalText(l10n, const PostgrestException(message: 'cannot execute INSERT', code: PgCode.readOnlyTransaction)),
      l10n.lookRefusedOnly,
    );
    expect(lookRefusalText(l10n, const PostgrestException(message: 'no', code: PgCode.insufficientPrivilege)), isNull);
  });
}
