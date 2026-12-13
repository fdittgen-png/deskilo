// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 10 -- the small progress mark of something in flight: inside a
// busy button, beside a row whose action runs, in place of a control while it
// sends. A read that waits for its page waits in `LoadingView` instead.
import 'package:flutter/material.dart';

import 'kit_metrics.dart';

/// The kit's progress mark for an action in flight, [KitMetrics.progressMark]
/// square.
class ProgressMark extends StatelessWidget {
  const ProgressMark({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: KitMetrics.progressMark,
    child: CircularProgressIndicator(strokeWidth: 2),
  );
}
