// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import 'me_columns.dart';
import 'me_says.dart';
import 'me_tokens.dart';

/// One part of a page: its name with what stands at the end of that line, what it is for, and its lines. `padded` for fields
/// and text, which bring no room of their own; `over` for what the part is narrowed by, above its name.
typedef MeSection = ({
  String id,
  Widget? over,
  String title,
  String? about,
  List<Widget> ends,
  bool padded,
  List<Widget> children,
});

/// The parts of a page under their headings, in the width that reads well; what is said of the whole page above them.
///
/// The parts are `<id>-section-<id of the part>`, their lines `<id>-card-<id of the part>`.
class MeSections extends StatelessWidget {
  const MeSections({super.key, required this.id, this.header = const [], required this.sections});

  final String id;
  final List<Widget> header;
  final List<MeSection> sections;

  @override
  Widget build(BuildContext context) {
    final quiet = Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText);
    return MeReadingColumn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final widget in header)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4),
              child: DefaultTextStyle.merge(style: quiet, child: widget),
            ),
          for (final section in sections)
            Column(
              key: ValueKey('$id-section-${section.id}'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (section.over case final over?)
                  Padding(padding: const EdgeInsets.only(top: MeSpace.s4), child: over),
                MeHeading(
                  section.title,
                  end: section.ends.isEmpty ? null : Row(mainAxisSize: MainAxisSize.min, children: section.ends),
                ),
                if (section.about case final words?)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(MeSpace.s4, 0, MeSpace.s4, MeSpace.s2),
                    child: Text(words, style: quiet),
                  ),
                Padding(
                  key: ValueKey('$id-card-${section.id}'),
                  padding: EdgeInsets.symmetric(horizontal: section.padded ? MeSpace.s4 : 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: section.children),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
