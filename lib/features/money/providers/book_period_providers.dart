// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2365 — the periods of the books and the log of accounting exports.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_info.dart';
import '../../../core/features/enabled_feature_keys.dart';
import '../../../core/trace/trace_logger.dart';
import '../application/book_period_commands.dart';
import '../data/supabase_book_period_repository.dart';
import 'credit_providers.dart';

final bookPeriodRepositoryProvider = Provider<BookPeriodRepository>(
  (ref) => SupabaseBookPeriodRepository(
    ref.watch(moneyClientProvider),
    appVersion: () => ref.read(appVersionProvider.future),
  ),
);

/// Closing and reopening a period, and the log of the files handed out: every export goes through it, so the last export is
/// read again here and not by each page that exports.
final bookPeriodCommandProvider = Provider<BookPeriodCommands>(
  (ref) => BookPeriodCommands(
    ref.watch(bookPeriodRepositoryProvider),
    onLogged: (workspaceId) {
      if (ref.mounted) ref.invalidate(bookPeriodsProvider(workspaceId));
    },
  ),
);

/// The periods and the export log of one workspace.
final bookPeriodsProvider = FutureProvider.autoDispose
    .family<BookPeriodsOverview, String>(
      (ref, workspaceId) =>
          ref.watch(bookPeriodRepositoryProvider).fetch(workspaceId),
      name: 'bookPeriodsProvider',
    );

/// The same for a file that is being made, which never waits for them: none while the periods cannot be read, and none
/// where the function is off, as the server refuses to list them then. The year counts as open, so no file is called final by mistake.
final exportPeriodsProvider = FutureProvider.autoDispose.family<BookPeriodsOverview, String>((ref, workspaceId) async {
  if (!featureOn(ref.watch(enabledFeatureKeysProvider), accountingPeriodsKey, byDefault: true)) return const BookPeriodsOverview();
  try {
    return await ref.watch(bookPeriodsProvider(workspaceId).future);
  } on Exception catch (e, st) {
    TraceLogger.instance.warn('money', 'book periods unreadable', error: e, stackTrace: st);
    return const BookPeriodsOverview();
  }
}, name: 'exportPeriodsProvider');
