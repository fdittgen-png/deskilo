// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a listed business looks wherever Discover shows it: in the list, on the map, on its own page. Its colour is the one
// it has in the rest of Me, so a place the person belongs to is known again among those they only look at.
import 'package:flutter/material.dart';

import '../../../core/ui/me_kit/business_icon.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/presentation/business_kind_names.dart';
import '../../workspace/presentation/widgets/workspace_avatar.dart';
import '../domain/place_summary.dart';
import '../domain/public_workspace.dart';

/// The colour of [place].
Color placeHueOf(BuildContext context, PublicWorkspace place) => MeTokens.of(context).sourceHueOf(place.id);

/// The town and the kind of [place], as far as it published them; never the host it is served from. #3554 -- the kind is
/// its primary one this app can name; the legal form stands in for it only from an installation that publishes no kind.
String placeTownAndKind(AppLocalizations l10n, PublicWorkspace place) => [
  cityOfAddress(place.text('address')),
  place.kinds.map((code) => businessKindLabel(l10n, code)).nonNulls.firstOrNull ??
      switch (PublicHostType.fromWire(place.text('host_type'))) {
        PublicHostType.association => l10n.portalAssociation,
        PublicHostType.company => l10n.portalCompany,
        PublicHostType.person => '',
      },
].where((part) => part.isNotEmpty).join(' · ');

/// The picture [place] published, where it can be shown; null otherwise.
Uri? _placePictureOf(PublicWorkspace place) {
  final picture = Uri.tryParse(place.text('image_url'));
  return picture == null || picture.scheme != 'https' || picture.host.isEmpty || picture.userInfo.isNotEmpty
      ? null
      : picture;
}

/// The picture of [place], or the first letters of its name in its colour. Neither is an identity check.
class PlaceFace extends StatelessWidget {
  const PlaceFace(this.place, {super.key, required this.keys, this.size = MeSpace.s14});

  final PublicWorkspace place;

  /// What its keys begin with: `<keys>-image`, `<keys>-initial`.
  final String keys;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letters = BusinessFace(
      key: ValueKey('$keys-initial'),
      id: place.id,
      name: place.name,
      // what is listed may come from any server, and the id is only that server's word
      here: false,
      size: size,
    );
    final picture = _placePictureOf(place);
    if (picture == null) return letters;
    return ClipRRect(
      borderRadius: BusinessIcon.cornersOf(size),
      child: Image.network(
        picture.toString(),
        key: ValueKey('$keys-image'),
        width: size,
        height: size,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (_, error, stack) => letters,
      ),
    );
  }
}

/// The picture [place] published, over what is told of it; nothing where it published none.
class PlacePicture extends StatelessWidget {
  const PlacePicture(this.place, {super.key});

  final PublicWorkspace place;

  /// How tall it is: as much as leaves the first button in sight.
  static const double _height = 160;

  @override
  Widget build(BuildContext context) {
    final picture = _placePictureOf(place);
    if (picture == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: MeSpace.s4, right: MeSpace.s4, bottom: MeSpace.s3),
      child: ClipRRect(
        borderRadius: MeRadius.cardAll,
        child: Image.network(
          picture.toString(),
          key: const ValueKey('public-workspace-picture'),
          width: double.infinity,
          height: _height,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (_, error, stack) => const SizedBox.shrink(),
        ),
      ),
    );
  }
}
