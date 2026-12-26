// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The table stands beside the manifest and not in its entries, because the files of the manifest are at their length
// already. A lint holds the two together: test/lint/feature_when_off_test.dart.
import 'package:meta/meta.dart';

import 'feature_when_off_billing.dart';
import 'feature_when_off_buying.dart';
import 'feature_when_off_kind.dart';
import 'feature_when_off_people.dart';
import 'feature_when_off_places.dart';
import 'feature_when_off_space.dart';
import 'feature_when_off_trade.dart';
import 'workspace_feature.dart';

export 'feature_when_off_kind.dart';

/// Every line of the table, by switch. Read one with [whenOffOf]; the whole is for the lint that compares it with the
/// manifest.
@visibleForTesting
const Map<WorkspaceFeature, WhenOff> whenOffTable = {
  ...whenOffPlaces,
  ...whenOffPeople,
  ...whenOffSpace,
  ...whenOffBilling,
  ...whenOffBuying,
  ...whenOffTrade,
};

/// What [feature] does when it is off. The one way to read the table; the lint proves that every switch has its line.
WhenOff whenOffOf(WorkspaceFeature feature) => whenOffTable[feature]!;
