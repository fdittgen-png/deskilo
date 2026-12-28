// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two places a group conversation has for its WhatsApp group: the way there under its head, and the choice in its details. The
// groups belong to the members; the app puts both here.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/member_note.dart';

/// What the app puts into the two places: the way to the group, with the newest page of the messages, the oldest first, and the choice of
/// it. Nothing stands there where no app gives it.
final conversationWhatsappPlacesProvider = Provider<
  ({
    Widget Function(String conversationId, {required String title, required List<MemberNote> newest}) way,
    Widget Function(String conversationId) choice,
  })
>(
  (ref) => (
    way: (_, {required title, required newest}) => const SizedBox.shrink(),
    choice: (_) => const SizedBox.shrink(),
  ),
  name: 'conversationWhatsappPlacesProvider',
);
