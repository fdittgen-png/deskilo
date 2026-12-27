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

/// The icon of the business [id], called [name] here: the one it chose where the person belongs to it, else the first
/// letters of its name in the colour of its id, since nobody else is given its picture.
class BusinessFace extends ConsumerWidget {
  const BusinessFace({super.key, required this.id, required this.name, this.size = MeLayout.faceSize});

  /// Its id, alone or behind the installation it is on.
  final String id;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final local = id.split(':').last;
    final own = ref.watch(
      myWorkspacesProvider.select((mine) => mine.value?.where((space) => space.id == local).firstOrNull),
    );
    return own == null
        ? MeFace.business(name, hue: MeTokens.of(context).sourceHueOf(id), size: size)
        : WorkspaceAvatar(workspace: own.copyWith(name: name), radius: size / 2);
  }
}
