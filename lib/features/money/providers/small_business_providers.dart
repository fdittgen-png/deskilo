// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/read_to_end.dart';
import '../../../core/time/business_day_providers.dart';
import '../../../core/time/clock.dart';
import '../data/supabase_small_business_turnover.dart';
import '../domain/small_business_threshold.dart';
import '../domain/small_business_turnover.dart';
import 'credit_providers.dart';
import 'invoice_book_providers.dart';
import 'money_workspace_seam.dart';

export '../domain/small_business_threshold.dart';
export '../domain/small_business_turnover.dart';

/// Who counts the turnover; the Demo counts its own.
final smallBusinessTurnoverReaderProvider = Provider<SmallBusinessTurnoverReader>(
  (ref) => SupabaseSmallBusinessTurnover(ref.watch(moneyClientProvider)),
);

/// Whether the person sees the finances of the open business.
final readsFinancesProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewFinances),
  name: 'readsFinancesProvider',
);

/// Which business the standing is asked of.
typedef _SmallBusinessPlace = ({String country, String currency});

/// The turnover of the open business this year and the year before; null where its country has no limit in its currency, and
/// for a person who may not see the finances. A server that cannot say it leaves the invoices, without the till.
final smallBusinessStandingProvider = FutureProvider.autoDispose.family<SmallBusinessStanding?, _SmallBusinessPlace>((
  ref,
  place,
) async {
  final business = ref.watch(invoicingBusinessProvider);
  // asked again at the midnight of the business: the new year changes the answer
  final calendar = ref.watch(readyWorkspaceContextProvider)?.calendar;
  if (calendar != null) ref.watch(businessTodayProvider(calendar.timezone));
  final today = business.dayOf(ref.watch(clockProvider).now());
  if (!ref.watch(readsFinancesProvider)) return null;
  if (smallBusinessThresholds(country: place.country, currency: place.currency, asOf: isoDay(today)).isEmpty) return null;
  final reader = ref.watch(smallBusinessTurnoverReaderProvider);
  // the invoices are asked for only when the server has no answer
  return readToEnd(ref, () async {
    Future<SmallBusinessTurnover> of(int year) async {
      final ask = (workspaceId: business.id, country: place.country, currency: place.currency, year: year);
      return await reader.read(ask) ??
          smallBusinessTurnoverOf(
            ask: ask,
            sold: soldByInvoice(await ref.watch(invoicesProvider.future), business.dayOf),
            asOf: isoDay(year == today.year ? today : DateTime(year, 12, 31)),
            tillCounted: false,
          );
    }

    final years = await Future.wait([of(today.year), of(today.year - 1)]);
    return (running: years.first, before: years.last);
  });
}, name: 'smallBusinessStandingProvider');

/// Reads the turnover once more, after a read that failed.
void readSmallBusinessAgain(WidgetRef ref, {required String country, required String currency}) =>
    ref.invalidate(smallBusinessStandingProvider((country: country, currency: currency)));
