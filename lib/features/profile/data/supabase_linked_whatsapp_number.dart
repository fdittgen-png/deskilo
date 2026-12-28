// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/backend/connected_installations.dart';
import '../../../core/phone/phone_entry.dart';
import '../domain/linked_whatsapp_number.dart';
import 'supabase_profile_repository.dart';

/// Writes the number through the connection the person has with that installation, as the account they have there: the
/// same write, with the same checks, as for the number here.
class SupabaseLinkedWhatsappNumber implements LinkedWhatsappNumber {
  const SupabaseLinkedWhatsappNumber(this._connections);

  final ConnectedInstallations _connections;

  @override
  Future<void> save(String source, PhoneEntry number) =>
      _connections.use(source, (client) => SupabaseProfileRepository(client).updateWhatsapp(number));
}
