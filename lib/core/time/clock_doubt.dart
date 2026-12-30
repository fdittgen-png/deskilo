// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A server refused a call because the date of the business had been changed. Whoever holds that date reads it again.
import 'package:flutter/foundation.dart';

/// Counts the calls refused for an old date of a business.
final clockDoubts = ValueNotifier<int>(0);
