// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;

import '../../../core/backend/connected_installation_providers.dart';
import '../data/supabase_linked_whatsapp_number.dart';
import '../domain/linked_whatsapp_number.dart';

/// Who writes the own WhatsApp number on another installation, for a conversation that is held there.
final linkedWhatsappNumberProvider = Provider<LinkedWhatsappNumber>(
  (ref) => SupabaseLinkedWhatsappNumber(ref.watch(connectedInstallationsProvider)),
  name: 'linkedWhatsappNumberProvider',
);
