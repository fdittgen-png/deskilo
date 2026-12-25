// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/workspace_providers.dart';
import '../application/take_on_run.dart';
import '../data/supabase_take_on_repository.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_file.dart';
import '../domain/take_on_repository.dart';

/// The files the selected business brings from another system. The Demo and the tests replace it.
final takeOnRepositoryProvider = Provider<TakeOnRepository>(
  (ref) => SupabaseTakeOnRepository(ref.watch(selectedWorkspaceClientProvider)),
);

/// The files of a business by its id, the newest first.
final takeOnBatchesProvider = FutureProvider.autoDispose.family<List<TakeOnBatch>, String>(
  (ref, workspaceId) => ref.watch(takeOnRepositoryProvider).batches(workspaceId),
);

/// The file a person is bringing into a business, by the id of the business.
final takeOnRunProvider = NotifierProvider.autoDispose.family<TakeOnRunner, TakeOnProgress?, String>(TakeOnRunner.new);

/// Holds the run of one business for the page: what it does now, or null while no file is chosen.
class TakeOnRunner extends Notifier<TakeOnProgress?> {
  /// The run of the business [workspaceId].
  TakeOnRunner(this.workspaceId);

  /// The id of the business.
  final String workspaceId;

  late TakeOnRun _run;

  @override
  TakeOnProgress? build() {
    _run = TakeOnRun(
      ref.watch(takeOnRepositoryProvider),
      workspaceId,
      onChange: (progress) {
        if (ref.mounted) state = progress;
      },
    );
    return null;
  }

  /// Hands [file] over and checks it.
  Future<void> bring(TakeOnFile file) => _whole((run) => run.bring(file));

  /// Goes on with a file brought before.
  Future<void> open(TakeOnBatch batch) => _whole((run) => run.open(batch));

  /// Checks what is not checked yet.
  Future<void> check() => _whole((run) => run.check());

  /// Adds the accepted lines, once the person says so.
  Future<void> add() => _whole((run) => run.add());

  /// Lets [step] come to its end also when the person leaves the page meanwhile, and shows the file in the list as it
  /// stands then.
  Future<void> _whole(Future<TakeOnProgress> Function(TakeOnRun run) step) async {
    final link = ref.keepAlive();
    try {
      await step(_run);
    } finally {
      link.close();
      if (ref.mounted) ref.invalidate(takeOnBatchesProvider(workspaceId));
    }
  }
}
