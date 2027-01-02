// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes and appointments a person has coming, for the page about them. The members feature names what it shows; the
// app fills it from the feature that keeps the sessions, so this feature does not import it.
import 'package:flutter/widgets.dart' show BuildContext, VoidCallback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A class or an appointment somebody has coming: its booking, when it starts, and its service. [open] shows who comes to
/// it, or null for a reader who may not see that.
typedef ComingSession = ({String id, DateTime startsAt, String service, void Function(BuildContext context)? open});

/// What is known of them, and how they are asked for again after a failure.
typedef ComingSessions = ({AsyncValue<List<ComingSession>> read, VoidCallback retry});

/// The coming classes and appointments of a member of a business, the next one first; none until the app fills it, and none
/// for a reader who may not know them.
final memberComingSessionsProvider =
    Provider.autoDispose.family<ComingSessions, ({String workspaceId, String memberId})>(
      (ref, key) => noComingSessions,
      name: 'memberComingSessionsProvider',
    );

/// The answer where no classes and no appointments are shown.
final ComingSessions noComingSessions = (read: const AsyncData([]), retry: () {});
