// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/backend/context_client_providers.dart' show selectedWorkspaceHostProvider;
import '../../../workspace/domain/member_note.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/messenger.dart';
import 'whatsapp_handover_strip.dart';
import 'whatsapp_share.dart';

export 'whatsapp_share.dart' show WhatsappAskedBar;

/// The way to WhatsApp in the head of a conversation of the messenger: between two people, or of two in a [business] on
/// another server. [write] sends what the person wrote down.
Widget contextWhatsappStrip(
  WhatsappPlace place, {
  required String who,
  required List<ContextMessage> messages,
  required Future<void> Function(String text) write,
  String business = '',
}) =>
    WhatsappHandoverStrip(
      place: place,
      who: who,
      business: place.kind == MessageContextKind.space ? business : '',
      messages: [
        for (final m in messages)
          if (!m.isNotice) (id: m.id, text: m.body, mine: m.mine, locked: m.noForward),
      ],
      onWrite: (body) async {
        await write(body);
        return true;
      },
    );

/// The conversation of a business the person is in, on the server that business is on.
WhatsappPlace _businessPlace(WidgetRef ref, String conversationId) {
  final selected = ref.watch(selectedWorkspaceHostProvider);
  final here = ref.watch(currentWorkspaceProvider).value?.id;
  return (
    kind: MessageContextKind.space,
    id: conversationId,
    source: selected != null && selected.workspaceId == here ? selected.source : '',
  );
}

/// The way to WhatsApp in a conversation of two in a business, in every frame it is shown in. [write] sends what the person
/// wrote down.
Widget businessWhatsappStrip(
  String conversationId, {
  required String who,
  required String? me,
  required List<MemberNote> newest,
  required Future<bool> Function(String body) write,
}) =>
    Consumer(
      builder: (context, ref, _) {
        // A business that forwards nothing lets nothing be quoted either.
        final forwarding = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.messageForwarding);
        return WhatsappHandoverStrip(
          place: _businessPlace(ref, conversationId),
          who: who,
          business: ref.watch(currentWorkspaceProvider).value?.name ?? '',
          messages: [
            for (final n in newest)
              if (n.notice == null) (id: n.id, text: n.body, mine: n.fromMemberId == me, locked: n.noForward || !forwarding),
          ],
          onWrite: write,
        );
      },
    );

/// The question for the own number above the input field of a conversation of two in a business.
Widget businessWhatsappAsked(String conversationId, {required String who}) =>
    Consumer(builder: (context, ref, _) => WhatsappAskedBar(place: _businessPlace(ref, conversationId), who: who));
