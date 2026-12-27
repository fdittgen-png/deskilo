// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../directory/domain/messenger_kinds.dart';
import '../../../../directory/presentation/messenger/whatsapp_handover_strip.dart';
import '../../../domain/member_note.dart';
import '../../../providers/workspace_providers.dart';

/// The way to WhatsApp in the header of a conversation of two in a business. [write] sends what the person wrote down.
Widget businessWhatsappStrip(
  String conversationId, {
  required String who,
  required String? me,
  required List<MemberNote> newest,
  required Future<bool> Function(String body) write,
}) =>
    Consumer(
      builder: (context, ref, _) => WhatsappHandoverStrip(
        place: (kind: MessageContextKind.space, id: conversationId, source: ''),
        who: who,
        business: ref.watch(currentWorkspaceProvider).value?.name ?? '',
        messages: [
          for (final n in newest)
            if (n.notice == null) (text: n.body, mine: n.fromMemberId == me, locked: n.noForward),
        ],
        onWrite: write,
      ),
    );
