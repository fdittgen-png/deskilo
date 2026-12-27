// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The icon of a business with what it chose for itself: its picture, its letters and their colour. The drawing is the
// kit's; here is only where the choice comes from, the same for the desk, for Me and for a message.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_branding.dart';
import '../../providers/workspace_providers.dart';

/// The icon of [workspace], which the person belongs to.
class WorkspaceAvatar extends ConsumerWidget {
  const WorkspaceAvatar({super.key, required this.workspace, this.radius = 20});
  final Workspace workspace;

  /// Half its side.
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final symbol = WorkspaceSymbol.of(workspace.branding);
    return MeFace.business(
      workspace.name,
      hue: symbol == null ? MeTokens.of(context).sourceHueOf(workspace.id) : Color(symbol.argb),
      letters: symbol?.text,
      picture: ref.watch(workspaceEmblemOfProvider(workspace.id)).value,
      size: radius * 2,
    );
  }
}

/// The icon of the business [id], called [name] here: the one it chose where it is one of the person's own, else the
/// first letters of its name in the colour of its id, since nobody else is given its picture.
class BusinessFace extends ConsumerWidget {
  const BusinessFace({
    super.key,
    required this.id,
    required this.name,
    required this.here,
    this.size = MeLayout.faceSize,
  });

  /// Its id, alone or behind the installation it is on.
  final String id;
  final String name;

  /// Whether the business is known to be of the installation the person is signed in to, which is where their own
  /// businesses are read. Another one gives its ids itself, and one of them may be that of a business of theirs: so the
  /// caller says it from where it read the business, and says false where it does not know.
  final bool here;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plain = MeFace.business(name, hue: MeTokens.of(context).sourceHueOf(id), size: size);
    if (!here) return plain;
    final local = id.split(':').last;
    final own = ref.watch(
      myWorkspacesProvider.select((mine) => mine.value?.where((space) => space.id == local).firstOrNull),
    );
    return own == null ? plain : WorkspaceAvatar(workspace: own.copyWith(name: name), radius: size / 2);
  }
}
