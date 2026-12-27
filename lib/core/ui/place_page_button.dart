// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The small way to the page of a place, from every page that names one.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/context_l10n.dart';
import '../navigation/place_seams.dart';
import '../navigation/routes.dart';
import '../places/plan_places.dart';

/// Opens the page of [place]: a button with its words, or its sign alone in a line that has no room for more. Nothing while
/// places have no pages.
class PlacePageButton extends ConsumerWidget {
  const PlacePageButton({required this.place, this.signOnly = false, this.name, this.onLeave, super.key});

  final PlaceRef place;
  final bool signOnly;

  /// The name of the place, said with the sign: a list has one sign for each of its places.
  final String? name;

  /// Closes what stands over the page before it opens; null where nothing does.
  final VoidCallback? onLeave;

  /// Opens the page.
  void _open(BuildContext context) {
    final router = GoRouter.of(context);
    onLeave?.call();
    unawaited(router.push<void>(Routes.place(place.kind, place.id)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(placePagesProvider)) return const SizedBox.shrink();
    final l10n = context.l10n;
    const icon = Icon(Icons.place_outlined);
    if (!signOnly) return TextButton.icon(icon: icon, label: Text(l10n.placePageOpen), onPressed: () => _open(context));
    return IconButton(
      icon: icon,
      tooltip: name == null ? l10n.placePageOpen : l10n.labelWithValue(l10n.placePageOpen, name!),
      onPressed: () => _open(context),
    );
  }
}
