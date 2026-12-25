// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/picked_file_limits.dart';
import '../../../core/settings/active_settings.dart';
import '../../../core/settings/setting_defaults.g.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/take_on_choice.dart';
import '../application/take_on_hand_over.dart';
import '../application/take_on_keep.dart';
import '../application/take_on_run.dart';
import '../data/supabase_take_on_repository.dart';
import '../domain/take_on_batch.dart';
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

/// Makes the files a person keeps.
final takeOnKeepProvider = Provider<TakeOnKeep>((ref) => TakeOnKeep(ref.watch(takeOnRepositoryProvider)));

/// The files of a business by its id, the newest first.
final takeOnBatchesProvider = FutureProvider.autoDispose.family<List<TakeOnBatch>, String>(
  name: 'takeOnBatchesProvider',
  (ref, workspaceId) => ref.watch(takeOnRepositoryProvider).batches(workspaceId),
  // the page says that the list could not be read and offers to read it again
  retry: (_, _) => null,
);

/// The kinds of files the person may bring into the open business, in the order they are brought; none while the function
/// is off. Who may write a record is told by the features that own it, so the app sets this
/// (lib/app/take_on_wiring.dart).
final takeOnKindsProvider = Provider<List<TakeOnKind>>((ref) => const []);

/// Answers the lines of the example of a kind for a business, in the language with the given code.
typedef TakeOnExample =
    Future<List<Map<String, String>>> Function(String workspaceId, TakeOnKind kind, String language);

/// The example a person can take where nobody has a file at hand: the Demo sets it, everywhere else there is none.
final takeOnExampleProvider = Provider<TakeOnExample?>((ref) => null);

/// How many days the open business keeps what the lines of a file say.
final takeOnKeepDaysProvider = Provider<int>((ref) {
  final settings = ref.watch(activeSettingsProvider);
  return settings != null && settings.definitions.containsKey(_keepDays)
      ? settings.read<int>(_keepDays)
      : SettingDefaults.takeOnKeepDays;
});

const _keepDays = 'take_on.keep_days';

/// One file of a business: the id of the business and the one of the file on the server.
typedef TakeOnFileId = ({String workspaceId, String batchId});

/// The run of one file.
final takeOnRunProvider = NotifierProvider.autoDispose.family<TakeOnRunner, TakeOnProgress?, TakeOnFileId>(
  TakeOnRunner.new,
);

/// Holds the run of one file for its page: where the file is now, or null before the run began.
class TakeOnRunner extends Notifier<TakeOnProgress?> {
  /// The run of [file].
  TakeOnRunner(this.file);

  /// Which file it is.
  final TakeOnFileId file;

  late TakeOnRun _run;

  @override
  TakeOnProgress? build() {
    _run = TakeOnRun(
      // Read, not watched: a change of the business in the middle of a step would begin a second run beside the first.
      ref.read(takeOnRepositoryProvider),
      file.workspaceId,
      onChange: (progress) {
        if (ref.mounted) state = progress;
      },
    );
    return null;
  }

  /// Begins with [batch] and checks it to the end.
  Future<void> open(TakeOnBatch batch) => _whole((run) => run.open(batch));

  /// Asks where the file stands and checks what is not checked yet.
  Future<void> check() => _whole((run) => run.check());

  /// Adds the accepted lines, once the person says so.
  Future<void> add() => _whole((run) => run.add());

  /// Takes back what the file wrote, once the person says so.
  Future<void> takeBack() => _whole((run) => run.takeBack());

  /// Lets [step] come to its end also when the person leaves the page meanwhile.
  Future<void> _whole(Future<TakeOnProgress> Function(TakeOnRun run) step) async {
    final link = ref.keepAlive();
    try {
      await step(_run);
    } finally {
      link.close();
    }
  }
}
