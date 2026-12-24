// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Everything the app asks of the recorder once it is there, one function each.
// Only recorder_gate.dart imports this file, and only deferred: a plain import
// would put the whole recorder back into the first download of the web.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers/recorder_providers.dart';
import 'screens/task_recorder_screen.dart';
import 'screens/task_wizard_screen.dart';
import 'screens/task_workbench_screen.dart';
import 'widgets/recording_indicator.dart';

/// The task wizard: guides, recordings and tools.
Widget wizardPage() => const TaskWizardScreen();

/// The recorder's own page.
Widget recorderPage() => const TaskRecorderScreen();

/// The local task workbench.
Widget workbenchPage() => const TaskWorkbenchScreen();

/// The live layer over [child]: the capture, the bar of a recording and the
/// guide that is running.
Widget liveLayer({required GoRouter router, required Widget child}) =>
    LiveIndicator(router: router, child: child);

/// Takes this account's expired recordings away and answers how many went.
Future<int> takeExpiredAway(Ref ref) =>
    ref.read(expiredRecordingsGoneProvider.future);
