// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart';

import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../workspace/presentation/widgets/workspace_avatar.dart';
import '../../domain/messenger.dart';

/// Whom a conversation is with, the same in the list and over the thread: a person, a group, or the business that was asked.
class ConversationFace extends StatelessWidget {
  const ConversationFace({super.key, required this.kind, required this.title, this.business, this.here = false, this.group = false});

  final MessageContextKind kind;
  final String title;

  /// The id of the business it takes place in.
  final String? business;

  /// Whether that business is of the installation the person is signed in to; false where it is not known.
  final bool here;

  /// Whether a conversation in a business is one of several people.
  final bool group;

  @override
  Widget build(BuildContext context) => switch ((kind, business)) {
    (MessageContextKind.accountGroup, _) => const MeFace.group(),
    (MessageContextKind.space, _) when group => const MeFace.group(),
    (MessageContextKind.inquiryOut, final business?) => BusinessFace(id: business, name: title, here: here),
    _ => MeFace.person(title),
  };
}

/// The colour of the messages of a conversation in [business]; none between people.
Color? conversationHue(BuildContext context, String? business) =>
    business == null ? null : MeTokens.of(context).sourceHueOf(business);
