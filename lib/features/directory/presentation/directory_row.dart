// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/kit/test_mark.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/public_workspace.dart';
import 'place_look.dart';
import 'public_profile_facts.dart';
import 'public_service_line.dart';
import 'saved_place_button.dart';

/// How many published services an entry names; the page lists them all.
const int _servicesShown = 3;

/// One listed place: its name, where and what it is, what it published to be compared by, and three separate actions
/// (Bookmark, Locate on map, View). A tap on its words views it too; the buttons stand beside the words and never inside
/// another control, so the keyboard and a screen reader walk the text and then the actions, place after place, in the order
/// the list shows them.
class DirectoryRow extends StatelessWidget {
  const DirectoryRow({
    super.key,
    required this.workspace,
    required this.selected,
    required this.onView,
    required this.onLocate,
  });

  final PublicWorkspace workspace;

  /// The same selection as the map's pin.
  final bool selected;
  final VoidCallback onView;
  final VoidCallback onLocate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, place = workspace, id = '${place.source}/${place.id}';
    final where = placeTownAndKind(l10n, place), description = place.text('description');
    // #3554 -- up to three published services, each in its own currency, named, with its tax word: never a "from" price
    // across them
    final format = personalFormatOf(context);
    return MeEntry(
      key: ValueKey('directory-row-$id'),
      title: place.name,
      hue: placeHueOf(context, place),
      corner: place.isTest ? const TestMark() : null,
      open: selected,
      face: PlaceFace(
        place,
        keys: 'directory-picture-$id',
        // a phone keeps the room for the words
        size: WindowClass.of(context).atLeast(WindowClass.medium) ? MeSpace.s14 : MeLayout.faceSize,
      ),
      lines: [
        if (where.isNotEmpty) Text(where),
        if (description.isNotEmpty) Text(description, maxLines: 2, overflow: TextOverflow.ellipsis),
        for (final service in place.services.take(_servicesShown))
          Text(
            publicServiceLine(l10n, service, publicServicePrice(l10n, service, format.moneyNamed(service.currency).formatMinor)),
          ),
        PublicProfileSigns(workspace: place),
      ],
      buttonOpens: true,
      onTap: onView,
      button: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SavedPlaceButton(workspace: place, iconOnly: true),
          IconButton(
            key: ValueKey('directory-locate-$id'),
            tooltip: l10n.directoryLocate,
            icon: const Icon(Icons.location_on_outlined),
            onPressed: onLocate,
          ),
          FilledButton.tonal(
            key: ValueKey('directory-view-$id'),
            onPressed: onView,
            child: Text(l10n.discoveryView),
          ),
        ],
      ),
    );
  }
}
