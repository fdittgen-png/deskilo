// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3619 (desk M6) — a long form of sections, one shown at a time. From the
// expanded window class the sections are listed on the left and the chosen
// one stands beside the list in a form column; below it the page is the list
// first, and a chosen section takes its place until the reader goes back.
// Every section stays mounted, so one form keeps its drafts and its one Save;
// a section that is not shown is not painted, not a Tab stop and not read by
// a screen reader. The page names the shown section in its address
// (`?section=<id>`, see `AddressedSections`).
import 'dart:async';

import 'package:flutter/material.dart';

import '../../navigation/address_query.dart';
import '../../theme/app_spacing.dart';
import '../adaptive/page_measure.dart';
import '../adaptive/window_class.dart';
import '../unsaved_changes_guard.dart';

/// The width of the section list beside a section.
const double _listWidth = 280;

/// One section: its id (in the address), its title and what it holds.
@immutable
class BesideSection {
  const BesideSection({
    required this.id,
    required this.title,
    required this.child,
    this.icon,
    this.destructive = false,
  });

  final String id;
  final String title;
  final IconData? icon;
  final bool destructive;
  final Widget child;
}

/// What a page of [AddressedSections] shows now, for the page to build its
/// bar, its way back and its foot around.
@immutable
class SectionsView {
  const SectionsView({
    required this.shown,
    required this.alone,
    required this.toList,
    required this.body,
  });

  /// The id of the section the reader sees; null while only the list is.
  final String? shown;

  /// The section that has the page to itself, its title for the page's bar;
  /// null beside the list and on the list.
  final BesideSection? alone;

  /// Leads from the section [alone] back to the list.
  final VoidCallback toList;

  /// The list and the sections: the page's content.
  final Widget body;
}

/// Asks the [AddressedSections] above to show section [id] (a field of it
/// needs the reader: a validation problem).
class ShowSectionNotification extends Notification {
  ShowSectionNotification(this.id);
  final String id;
}

/// The sections of a page whose shown section is the one the address names,
/// or the one last chosen where the page is not under the router; a field
/// that asks for the reader ([ShowSectionNotification]) brings its section.
/// The page itself is [builder]'s: it places [SectionsView.body].
class AddressedSections extends StatefulWidget {
  const AddressedSections({
    super.key,
    required this.id,
    required this.sections,
    required this.builder,
  });

  /// Names the keys of the list (`<id>-sections`) and of its rows
  /// (`<id>-section-<section id>`).
  final String id;
  final List<BesideSection> sections;
  final Widget Function(BuildContext context, SectionsView view) builder;

  @override
  State<AddressedSections> createState() => _AddressedSectionsState();
}

/// Keeps the choice and each section's place in its own scroll.
class _AddressedSectionsState extends State<AddressedSections> {
  String? _chosen;
  final _scrolls = <String, ScrollController>{};

  /// The scroll of section [id].
  ScrollController _scrollOf(String id) =>
      _scrolls.putIfAbsent(id, ScrollController.new);

  /// Shows section [id] from its top; null shows the list.
  void _select(String? id) {
    final scroll = _scrolls[id];
    if (scroll != null && scroll.hasClients) scroll.jumpTo(0);
    unawaited(
      LeaveGuards.stay(() {
        if (!setAddressQuery(context, {'section': id})) {
          setState(() => _chosen = id);
        }
      }),
    );
  }

  @override
  void dispose() {
    for (final scroll in _scrolls.values) {
      scroll.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final beside =
        WindowClass.of(context).index >= WindowClass.expanded.index;
    final asked = addressQuery(context, 'section') ?? _chosen;
    final named = widget.sections.where((s) => s.id == asked).firstOrNull;
    final shown = named ?? (beside ? widget.sections.firstOrNull : null);
    return NotificationListener<ShowSectionNotification>(
      onNotification: (note) {
        if (note.id != shown?.id) _select(note.id);
        return true;
      },
      child: Builder(
        builder: (context) => widget.builder(
          context,
          SectionsView(
            shown: shown?.id,
            alone: beside ? null : named,
            toList: () => _select(null),
            body: _SectionsBody(
              id: widget.id,
              sections: widget.sections,
              shown: shown?.id,
              beside: beside,
              scrollOf: _scrollOf,
              onSelect: _select,
            ),
          ),
        ),
      ),
    );
  }
}

/// The list and the sections, beside each other or one in the other's place.
/// One tree for both, so a window that is resized keeps what the fields hold.
class _SectionsBody extends StatelessWidget {
  const _SectionsBody({
    required this.id,
    required this.sections,
    required this.shown,
    required this.beside,
    required this.scrollOf,
    required this.onSelect,
  });

  final String id;
  final List<BesideSection> sections;
  final String? shown;
  final bool beside;
  final ScrollController Function(String id) scrollOf;
  final ValueChanged<String> onSelect;

  /// The rows of the sections; the one shown is marked.
  Widget _list(BuildContext context) {
    final danger = Theme.of(context).colorScheme.error;
    return ListView(
      key: ValueKey('$id-sections'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      children: [
        for (final s in sections)
          ListTile(
            key: ValueKey('$id-section-${s.id}'),
            leading: s.icon == null ? null : Icon(s.icon),
            title: Text(s.title),
            selected: s.id == shown,
            textColor: s.destructive ? danger : null,
            iconColor: s.destructive ? danger : null,
            onTap: () => onSelect(s.id),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      // Tab walks the list, then the shown section.
      PositionedDirectional(
        key: const ValueKey('list'),
        start: 0,
        end: beside ? null : 0,
        width: beside ? _listWidth : null,
        top: 0,
        bottom: 0,
        child: _Hidden(
          hidden: !beside && shown != null,
          child: FocusTraversalGroup(child: _list(context)),
        ),
      ),
      PositionedDirectional(
        key: const ValueKey('shown'),
        start: beside ? _listWidth : 0,
        end: 0,
        top: 0,
        bottom: 0,
        // Hidden as a whole on the list alone: its box would take the taps.
        child: _Hidden(
          hidden: shown == null,
          child: DecoratedBox(
          decoration: BoxDecoration(
            border: BorderDirectional(
              start: beside ? Divider.createBorderSide(context) : BorderSide.none,
            ),
          ),
          child: FocusTraversalGroup(
            child: Stack(
              fit: StackFit.expand,
              children: [
                for (final s in sections)
                  _Hidden(
                    key: ValueKey('$id-body-${s.id}'),
                    hidden: s.id != shown,
                    // A scroll of its own: a section opens at its top,
                    // however far the last one was read.
                    child: SingleChildScrollView(
                      controller: scrollOf(s.id),
                      padding: AppSpacing.gutterAll,
                      child: FormColumn(child: s.child),
                    ),
                  ),
              ],
            ),
          ),
        )),
      ),
    ],
  );
}

/// [child] kept mounted; while [hidden] it is not painted, takes no room,
/// is no Tab stop and is not read.
class _Hidden extends StatelessWidget {
  const _Hidden({super.key, required this.hidden, required this.child});

  final bool hidden;
  final Widget child;

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: hidden,
    child: ExcludeFocus(
      excluding: hidden,
      child: ExcludeSemantics(
        excluding: hidden,
        child: TickerMode(enabled: !hidden, child: child),
      ),
    ),
  );
}
