// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The values a master-data field offers, and the open list that shows them:
// the entry a keyboard would take is marked and kept in view.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// One valid value: its code and its name in the reader's language.
class MasterDataOption {
  const MasterDataOption({required this.code, required this.name});

  final String code;
  final String name;

  /// "France · FR".
  String get label => name == code ? code : '$name · $code';
}

/// Whether a part of [field] shows in the scrolling area around it.
bool isInSight(BuildContext field) {
  final box = field.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return true;
  final Object? area = RenderAbstractViewport.maybeOf(box);
  if (area is! RenderBox) return true;
  final shown = MatrixUtils.transformRect(box.getTransformTo(area), Offset.zero & box.size);
  return shown.overlaps(Offset.zero & area.size);
}

/// The open list, under the field or above it: where there is more room.
class MasterDataOfferList extends StatefulWidget {
  const MasterDataOfferList({
    super.key,
    required this.options,
    required this.marked,
    required this.onSelected,
  });

  final Iterable<MasterDataOption> options;

  /// The place of the entry Tab and Enter take; null while there is none.
  final int? marked;
  final ValueChanged<MasterDataOption> onSelected;

  @override
  State<MasterDataOfferList> createState() => _MasterDataOfferListState();
}

class _MasterDataOfferListState extends State<MasterDataOfferList> {
  final _scroll = ScrollController();

  /// On the marked entry, to keep it in view.
  final _markedKey = GlobalKey();

  @override
  void didUpdateWidget(MasterDataOfferList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.marked != null && widget.marked != oldWidget.marked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showMarked());
    }
  }

  /// Scrolls the marked entry into view. One too far away to be built is an
  /// end of the list: every other key moves the mark by a few entries.
  void _showMarked() {
    final marked = widget.marked;
    if (!mounted || marked == null || !_scroll.hasClients) return;
    final entry = _markedKey.currentContext?.findRenderObject();
    if (entry == null) {
      _scroll.jumpTo(marked == 0 ? 0 : _scroll.position.maxScrollExtent);
      return;
    }
    for (final edge in [ScrollPositionAlignmentPolicy.keepVisibleAtEnd, ScrollPositionAlignmentPolicy.keepVisibleAtStart]) {
      _scroll.position.ensureVisible(entry, alignmentPolicy: edge);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The mark is for a keyboard; choosing by touch shows none.
    final marked = FocusManager.instance.highlightMode == FocusHighlightMode.traditional ? widget.marked : null;
    return Align(
      alignment: AlignmentDirectional.topStart,
      // no taller than its entries, so a list above the field ends at the field
      heightFactor: 1,
      child: Material(
        elevation: 4,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280, maxWidth: 480),
          child: ListView(
            controller: _scroll,
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            children: [
              for (final (i, o) in widget.options.indexed)
                KeyedSubtree(
                  key: i == marked ? _markedKey : null,
                  child: ListTile(
                    key: ValueKey<String>('master-data-option-${o.code}'),
                    title: Text(o.label),
                    selected: i == marked,
                    selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
                    selectedColor: Theme.of(context).colorScheme.onSecondaryContainer,
                    onTap: () => widget.onSelected(o),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
