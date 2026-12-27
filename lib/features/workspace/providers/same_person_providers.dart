// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question "who is here already", for every form that makes a person or a company.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_same_person.dart';
import '../domain/same_person.dart';
import 'operation_context_providers.dart' show selectedWorkspaceClientProvider;

/// Asks who is here already. The Demo overrides it.
final samePersonPortProvider = Provider<SamePersonPort>(
  (ref) => SupabaseSamePerson(ref.watch(selectedWorkspaceClientProvider)),
  name: 'samePersonPortProvider',
);
