// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who answers the forms that ask who is here already: the server of the business that is open.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/people/same_person_port_provider.dart';
import '../features/workspace/data/supabase_same_person.dart';
import '../features/workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;

/// Puts the server's answer in the overrides of the app; the Demo has its own.
final Override samePersonFromApp = samePersonPortProvider.overrideWith(
  (ref) => SupabaseSamePerson(ref.watch(selectedWorkspaceClientProvider)),
);
