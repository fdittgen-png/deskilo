// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- what a write on a recurring expense refreshes besides its own reads: the decisions it raised (#1449), in
// one place for the creation form and the occurrence card.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../events/providers/event_providers.dart';

/// Refreshes the pending decisions after a schedule or an occurrence was written.
void refreshExpenseDecisions(WidgetRef ref) => ref.invalidate(eventsProvider);
