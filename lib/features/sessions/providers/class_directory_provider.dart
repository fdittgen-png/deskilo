// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/context_client_providers.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/reads.dart';
import '../../../core/state/settled_value.dart';
import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../data/class_directory.dart';
import 'recorded_session_providers.dart';
import 'recorded_sessions.dart';

export '../data/class_directory.dart'
    show
        ClassAudience,
        ClassBuyOffer,
        ClassBuyOutcome,
        ClassDirectory,
        ClassFeed,
        ClassListing,
        ClassPassOption,
        ClassPurchase,
        ClassPurchaseState,
        ClassTeacherOptIn;

final classDirectoryProvider = Provider.family<ClassDirectory, String?>((ref, workspace) {
  final client = workspace == null ? ref.watch(personalClientProvider) : ref.watch(selectedWorkspaceClientProvider);
  return HostedClassDirectory(client, workspace);
});

/// Reads a page of the class directory as pages show it: the server's own words, and invented teachers while the app is
/// being filmed. Booking and buying go to [classDirectoryProvider].
final classFeedReaderProvider = Provider.family<Future<ClassFeed> Function(int offset, {String? booking}), String?>((
  ref,
  workspace,
) {
  final directory = ref.watch(classDirectoryProvider(workspace));
  if (!ref.watch(recordingPrivacyProvider)) return directory.read;
  return (offset, {booking}) async {
    final feed = await directory.read(offset, booking: booking);
    final keys = await practitionerKeysOf(ref, {
      for (final t in feed.teachers) t.workspace,
      for (final c in feed.items) c.workspace,
    });
    return recordingClassFeed(feed, (id) => keys[id] ?? noPractitionerKeys);
  };
});

/// How far ahead the person looked in the directory of Me; null while they are on its first days.
final directoryUntilProvider = NotifierProvider.autoDispose<DirectoryUntil, DateTime?>(DirectoryUntil.new);

class DirectoryUntil extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void reach(DateTime until) {
    if (state?.isBefore(until) ?? true) state = until;
  }
}

/// What the server answers at once, one row more while there is another page.
const _page = 50;

/// One page of the directory of Me by the row it starts at, or the class of a booking. It stays failed until the person asks
/// again, so a failure is said at once and not after a row of silent tries.
final _directoryPageProvider = FutureProvider.autoDispose.family<ClassFeed, ({int offset, String? booking})>(
  (ref, page) => ref.watch(classFeedReaderProvider(null))(page.offset, booking: page.booking),
  retry: (_, _) => null,
  name: '_directoryPageProvider',
);

/// The classes of the directory of Me as far as they are read, null while nothing is; how their reads stand together.
typedef DirectoryClasses = ({AsyncValue<Object?> read, List<ClassListing>? classes});

/// The classes a person may book from Me by date, read on until those before [directoryUntilProvider] are all there. Before
/// them stands the class of the person's booking it is asked with, also one no directory shows. A page once read stays while
/// a further one is on its way.
final directoryClassesProvider = Provider.autoDispose.family<DirectoryClasses, String?>((ref, booking) {
  final until = ref.watch(directoryUntilProvider), keep = ref.watch(keepsShownPeopleProvider);
  AsyncValue<ClassFeed> pageAt(int offset, {String? booking}) =>
      ref.watch(_directoryPageProvider((offset: offset, booking: booking))).shownRead(keep: keep);
  final held = booking == null ? null : pageAt(0, booking: booking);
  final pages = <AsyncValue<ClassFeed>>[], listed = <ClassListing>[];
  var more = true;
  for (var offset = 0; more; offset += _page) {
    final page = pageAt(offset);
    pages.add(page);
    more = false;
    if (page.value case ClassFeed(:final items) when items.isNotEmpty) {
      listed.addAll(items.take(_page));
      more = items.length > _page && until != null && listed.last.start.isBefore(until);
    }
  }
  final booked = held?.value?.items.firstOrNull;
  return (
    read: asOneRead([?held, ...pages]),
    classes: (held ?? pages.first).hasValue
        ? [
            ?booked,
            for (final row in listed)
              if (row.id != booked?.id) row,
          ]
        : null,
  );
});

/// Reads the directory of Me again as far as it is shown.
void readDirectoryAgain(WidgetRef ref) => ref.invalidate(_directoryPageProvider);
