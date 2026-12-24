// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2388 — the recorder's pages that another screen opens, as routes with
// paths (they were `Navigator.push`es the router did not know). A link
// without the guide or the recording lands on the recorder.
//
// The router reads this file at the start of the app, so it names no page:
// whoever opens one hands it over.
import 'package:flutter/widgets.dart';

import '../../../core/navigation/page_spec.dart';
import 'recorder_addresses.dart' show taskRecorderRoute, taskWorkbenchRoute;
import 'recorder_page.dart';

/// The page that was handed over, as the router shows it.
Widget _handedOver(RecorderPage page) => page;

/// A guide being drafted.
const guideDraftPage = PageSpec<RecorderPage>(
  '$taskRecorderRoute/guide',
  _handedOver,
  fallback: taskRecorderRoute,
);

/// A stored recording, to review.
const recordingReviewPage = PageSpec<RecorderPage>(
  '$taskRecorderRoute/recording',
  _handedOver,
  fallback: taskRecorderRoute,
);

/// The storyboard under review. It scrolls by itself, so it has a page of its
/// own; a link without the storyboard lands on the workbench.
const storyboardPage = PageSpec<RecorderPage>(
  '$taskWorkbenchRoute/storyboard',
  _handedOver,
  fallback: taskWorkbenchRoute,
);

/// Every page above, for the router.
const recorderPages = <PageSpec<Object?>>[
  guideDraftPage,
  recordingReviewPage,
  storyboardPage,
];
