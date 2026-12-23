// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/member_monogram.dart';
import '../../providers/profile_providers.dart';

/// A member's avatar (0038): their uploaded photo when they set one, the
/// name's initial otherwise. Shared by the directory row and detail sheet
/// so photos appear everywhere the initial used to. The photo download is
/// gated on [avatarPath] — a member with no photo never triggers a fetch.
class MemberAvatar extends ConsumerWidget {
  const MemberAvatar({
    required this.memberId,
    required this.name,
    required this.avatarPath,
    this.radius = 20,
    this.backgroundColor,
    this.foregroundColor,
    super.key,
  });

  /// The member shown, whose monogram this is: every person of the business
  /// has a member id, with or without an account. Null for somebody the open
  /// business does not count, who shows the plain first letter.
  final String? memberId;

  /// Display name. #793 — the fallback glyph is the member's monogram
  /// when the workspace's member list can supply a unique one, and the
  /// plain first letter otherwise.
  final String name;

  /// The photo the member's profile names (`Profile.avatarPath`); null or
  /// empty skips the download entirely.
  final String? avatarPath;

  final double radius;
  final Color? backgroundColor;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // #793 — one member, one monogram. The map is keyed by member id and
    // is empty while the feature is off or the member list is still
    // loading, so an unknown face keeps the historical single letter.
    final initial =
        ref.watch(memberMonogramsProvider)[memberId] ?? plainInitial(name);
    final bg = backgroundColor ?? theme.colorScheme.primaryContainer;
    final fg = foregroundColor ?? theme.colorScheme.onPrimaryContainer;

    final path = avatarPath;
    final bytes = path == null || path.isEmpty
        ? null
        : ref.watch(memberAvatarProvider(path)).value;
    // Decode at DISPLAY size (#401): a camera-sized photo fed straight to
    // MemoryImage decodes at full resolution — tens of MB of bitmap to
    // paint a small circle, once per member row. ResizeImage makes the
    // engine decode to the circle's physical pixels instead.
    final targetWidth =
        (radius * 2 * MediaQuery.devicePixelRatioOf(context)).round();
    return CircleAvatar(
      radius: radius,
      backgroundColor: bg,
      foregroundColor: fg,
      backgroundImage: bytes == null
          ? null
          : ResizeImage(MemoryImage(bytes), width: targetWidth),
      // The initial stays as the fallback child; a loaded photo covers it.
      child: bytes == null
          ? Text(
              initial,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: radius * 0.8,
              ),
            )
          : null,
    );
  }
}

/// A [MemberAvatar] of the person known by their account alone, as a badge
/// names them: the same letters as everywhere else once the members are read.
class MemberAvatarOfAccount extends ConsumerWidget {
  const MemberAvatarOfAccount({
    required this.userId,
    required this.name,
    required this.avatarPath,
    this.radius = 20,
    super.key,
  });

  /// The auth user id of the person.
  final String userId;

  /// As [MemberAvatar.name].
  final String name;

  /// As [MemberAvatar.avatarPath].
  final String? avatarPath;

  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MemberAvatar(
    memberId: ref.watch(memberIdOfAccountProvider(userId)),
    name: name,
    avatarPath: avatarPath,
    radius: radius,
  );
}
