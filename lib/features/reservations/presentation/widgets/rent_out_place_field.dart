// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is rented out: a whole site, a floor, or an office, a table or a seat on it. One field that opens its list under
// itself: a search, the places with a price floor by floor, and those without one when they are asked for.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/search_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../money/domain/space_rental.dart';
import '../../../money/providers/space_rental_providers.dart';
import '../../domain/rent_out_places.dart';
import '../../providers/rent_out_places_provider.dart';
import 'rent_out_picked_field.dart';

/// What was chosen to rent out, by the name the form shows: a [place], or a whole [site].
typedef RentOutTarget = ({String name, RentalPlace? place, RentalSite? site});

/// The field of the place, [value] being the one chosen among those of [workspaceId].
class RentOutPlaceField extends StatefulWidget {
  const RentOutPlaceField({
    required this.workspaceId,
    required this.value,
    required this.fieldKey,
    required this.onChanged,
    super.key,
  });

  final String workspaceId;
  final RentOutTarget? value;

  /// The key the form reports this field's problem under.
  final String fieldKey;
  final ValueChanged<RentOutTarget> onChanged;

  @override
  State<RentOutPlaceField> createState() => _RentOutPlaceFieldState();
}

class _RentOutPlaceFieldState extends State<RentOutPlaceField> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PickedField(
        controlKey: 'space-rent-out-place',
        label: context.l10n.spaceRentalPlaceToRent,
        text: widget.value?.name ?? '',
        icon: _open ? Icons.expand_less : Icons.expand_more,
        fieldKey: widget.fieldKey,
        onPick: () => setState(() => _open = !_open),
      ),
      if (_open)
        _PlaceList(
          workspaceId: widget.workspaceId,
          selected: widget.value,
          onChosen: (target) {
            setState(() => _open = false);
            widget.onChanged(target);
          },
        ),
    ],
  );
}

/// One line of the list: a heading (a floor, or the places without a price), or something to rent out.
typedef _Line = ({String text, String? key, RentOutTarget? target});

/// The list under the field, read when it is opened.
class _PlaceList extends ConsumerStatefulWidget {
  const _PlaceList({required this.workspaceId, required this.selected, required this.onChosen});

  final String workspaceId;
  final RentOutTarget? selected;
  final ValueChanged<RentOutTarget> onChosen;

  @override
  ConsumerState<_PlaceList> createState() => _PlaceListState();
}

class _PlaceListState extends ConsumerState<_PlaceList> {
  // content-fit: about six places are seen at once; the rest scrolls inside, so the form keeps its other fields near
  static const double _listHeight = 320;

  final _search = TextEditingController();
  bool _unpriced = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Whether [name] holds every word searched for.
  bool _matches(String name) {
    final words = _search.text.toLowerCase().split(' ');
    final text = name.toLowerCase();
    return words.every(text.contains);
  }

  /// The sites and places of [all] that have a price, or with [priced] false those that have none, floor by floor.
  List<_Line> _lines(AppLocalizations l10n, RentOutPlaces all, {required bool priced}) {
    final lines = <_Line>[
      for (final site in all.sites)
        if (all.sitePriced(site) == priced)
          if ('${l10n.spaceRentalWholeSite} · ${site.name}' case final name when _matches(name))
            (text: name, key: 'rent-out-site-${site.id}', target: (name: name, place: null, site: site)),
    ];
    var floor = '';
    String? headed;
    for (final p in all.places) {
      final isFloor = p.place.kind == RentalPlaceKind.level;
      if (isFloor) floor = p.name;
      if (all.priced.contains(p.place.id) != priced || !_matches(p.path)) continue;
      if (headed != floor && floor.isNotEmpty) {
        lines.add((text: floor, key: null, target: null));
        headed = floor;
      }
      lines.add((
        // the floor is the heading above: only what comes after it is said again
        text: isFloor ? l10n.spaceRentalWholeFloor : p.path.substring(floor.length).replaceFirst(_pathMark, ''),
        key: 'rent-out-place-${p.place.id}',
        target: (name: p.path, place: p.place, site: null),
      ));
    }
    return lines;
  }

  /// What stands between a floor and the places on it in a path.
  static final _pathMark = RegExp(r'^\s*›\s*');

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = rentOutPlacesProvider(widget.workspaceId);
    return AsyncReadBody<RentOutPlaces>.part(
      value: ref.watch(provider),
      onRetry: () => ref
        ..invalidate(spaceRentalLinesProvider(widget.workspaceId))
        ..invalidate(spaceRentalFallbacksProvider(widget.workspaceId))
        ..invalidate(provider),
      retryKey: const ValueKey('rent-out-places-retry'),
      data: (all) => _list(l10n, all),
    );
  }

  Widget _list(AppLocalizations l10n, RentOutPlaces all) {
    if (all.places.isEmpty) return Text(l10n.spaceRentalNoPlaces, key: const ValueKey('rent-out-no-places'));
    final hasPriced = all.priced.isNotEmpty;
    final hasUnpriced = all.places.any((p) => !all.priced.contains(p.place.id));
    // where nothing has a price yet, the places without one are all there is to show
    final shown = [
      ..._lines(l10n, all, priced: true),
      if (_unpriced || !hasPriced) ...[
        if (_lines(l10n, all, priced: false) case final more when more.isNotEmpty) ...[
          (text: l10n.spaceRentalWithoutPrice, key: null, target: null),
          ...more,
        ],
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        AppSearchField(
          key: const ValueKey('rent-out-place-search'),
          controller: _search,
          label: l10n.spaceRentalPlaceSearch,
          onChanged: (_) => setState(() {}),
        ),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Text(l10n.spaceRentalNoMatch, key: const ValueKey('rent-out-no-match')),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: _listHeight),
            child: ListView.builder(
              shrinkWrap: true,
              primary: false,
              itemCount: shown.length,
              itemBuilder: (context, i) => _line(context, shown[i]),
            ),
          ),
        if (hasPriced && hasUnpriced)
          AppSwitchRow(
            key: const ValueKey('rent-out-show-unpriced'),
            title: l10n.spaceRentalShowUnpriced,
            value: _unpriced,
            onChanged: (on) => setState(() => _unpriced = on),
          ),
      ],
    );
  }

  Widget _line(BuildContext context, _Line line) {
    final target = line.target;
    if (target == null) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Semantics(header: true, child: Text(line.text, style: Theme.of(context).textTheme.titleSmall)),
      );
    }
    return ListTile(
      key: ValueKey(line.key ?? ''),
      dense: true,
      title: Text(line.text),
      selected: target.name == widget.selected?.name,
      onTap: () => widget.onChosen(target),
    );
  }
}
