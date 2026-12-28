// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups of the selected business: where they are read and written, and the ones meant for the person.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/whatsapp_group.dart';

/// Where the groups are read and written: the app puts the server of the selected business here, the Demo its own memory.
final whatsappGroupRepositoryProvider = Provider<WhatsappGroupRepository>(
  (ref) => throw UnimplementedError('the WhatsApp groups are wired by the app'),
  name: 'whatsappGroupRepositoryProvider',
);

/// The groups of a business meant for the person who is signed in.
final myWhatsappGroupsProvider = FutureProvider.autoDispose.family<List<MyWhatsappGroup>, String>(
  (ref, workspaceId) => ref.watch(whatsappGroupRepositoryProvider).mine(workspaceId),
  name: 'myWhatsappGroupsProvider',
);

/// All groups of a business, for those who manage them.
final managedWhatsappGroupsProvider = FutureProvider.autoDispose.family<List<ManagedWhatsappGroup>, String>(
  (ref, workspaceId) => ref.watch(whatsappGroupRepositoryProvider).all(workspaceId),
  name: 'managedWhatsappGroupsProvider',
);
