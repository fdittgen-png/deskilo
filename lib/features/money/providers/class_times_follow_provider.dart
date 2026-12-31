// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a changed service leaves behind in the timetable, as the service editor reaches it: the times planned already keep
// their places and room. The composition root wires it to the sheet that says so (the money feature never imports the
// sessions); with nothing wired the editor ends with its save.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/service_item.dart';

/// Says which planned times keep what the service was [before] it was saved as [after], and offers to bring them along;
/// opens nothing when there is none.
typedef ClassTimesFollow = Future<void> Function(
  BuildContext context,
  WidgetRef ref, {
  required String workspaceId,
  required ServiceItem before,
  required ServiceItem after,
});

/// Null while the business offers no sessions.
final classTimesFollowProvider = Provider<ClassTimesFollow?>((ref) => null);
