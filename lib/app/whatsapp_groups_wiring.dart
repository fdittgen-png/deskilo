// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the WhatsApp groups are given by the app: the server of the selected business.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/members/data/supabase_whatsapp_groups.dart';
import '../features/members/providers/whatsapp_group_providers.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// The live groups, on the selected business's client (main.dart).
final Override whatsappGroupsFromApp = whatsappGroupRepositoryProvider.overrideWith(
  (ref) => SupabaseWhatsappGroups(ref.watch(selectedWorkspaceClientProvider)),
);
