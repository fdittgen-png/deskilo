// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question "who is here already", for every form that makes a person or a company.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'same_person.dart';

/// Asks who is here already, as the app or the Demo gives it; null where neither does, and no form then asks.
final samePersonPortProvider = Provider<SamePersonPort?>((ref) => null, name: 'samePersonPortProvider');
