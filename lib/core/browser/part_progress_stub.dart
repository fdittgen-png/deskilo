// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart';

/// The per cent of the part being fetched that has arrived, or null where that is not known.
final ValueListenable<int?> partArrived = ValueNotifier(null);
