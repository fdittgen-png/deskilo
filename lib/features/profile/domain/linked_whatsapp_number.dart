// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/phone/phone_entry.dart';

/// The own WhatsApp number on another installation the person is connected with. Each installation keeps its own profile of
/// the person, so the number here says nothing about the one there.
abstract interface class LinkedWhatsappNumber {
  /// Writes [number] into the own profile on the installation [source]; the number of this installation stays as it is.
  Future<void> save(String source, PhoneEntry number);
}
