// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/picked_file_limits.dart';
import '../../../core/settings/active_settings.dart';
import '../../../core/settings/setting_defaults.g.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/take_on_choice.dart';
import '../application/take_on_hand_over.dart';
import '../application/take_on_run.dart';
import '../data/supabase_take_on_repository.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_file.dart';
import '../domain/take_on_kind.dart';
import '../domain/take_on_repository.dart';

/// The files the selected business brings from another system. The Demo and the tests replace it.
final takeOnRepositoryProvider = Provider<TakeOnRepository>(
  (ref) => SupabaseTakeOnRepository(ref.watch(selectedWorkspaceClientProvider)),
);

/// Reads a file on the person's device.
final takeOnChooserProvider = Provider<TakeOnChooser>(
  (ref) => TakeOnChooser(ref.watch(pickedFileLimitProvider(PickedFileKind.takeOn))),
);

/// Hands a file over to the server.
final takeOnHandOverProvider = Provider<TakeOnHandOver>((ref) => TakeOnHandOver(ref.watch(takeOnRepositoryProvider)));

/// The files of a business by its id, the newest first.
final takeOnBatchesProvider = FutureProvider.autoDispose.family<List<TakeOnBatch>, String>(
  (ref, workspaceId) => ref.watch(takeOnRepositoryProvider).batches(workspaceId),
  // the page says that the list could not be read and offers to read it again
  retry: (_, _) => null,
);

/// The kinds of files the person may bring into the open business, in the order they are brought; none while the function
/// is off. Who may write a record is told by the features that own it, so the app sets this
/// (lib/app/take_on_wiring.dart).
final takeOnKindsProvider = Provider<List<TakeOnKind>>((ref) => const []);

/// How many days the open business keeps what the lines of a file say.
final takeOnKeepDaysProvider = Provider<int>((ref) {
  final settings = ref.watch(activeSettingsProvider);
  return settings != null && settings.definitions.containsKey(_keepDays)
      ? settings.read<int>(_keepDays)
      : SettingDefaults.takeOnKeepDays;
});

const _keepDays = 'take_on.keep_days';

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
