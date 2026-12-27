// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S5 -- one part of the profile and who sees it: its glyph and name (or the question people ask about it), and
// a dial of the audiences this part may have, narrow to wide. Contact details and presence never offer "anyone signed
// in" (#2211). With chosen places the dial says how many; tapping that pill again changes them. About me carries the
// way to write the profession and bio it shows.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/me_kit/me_dial.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/visibility.dart';
import 'visibility_labels.dart';

/// The button under a note: what it is called, its key, and where it leads.
typedef MeNoteWay = ({String label, Key key, VoidCallback go});

class MeAudienceDial extends StatelessWidget {
  const MeAudienceDial({
    super.key,
    required this.field,
    required this.visibility,
    required this.onPick,
    this.question,
    this.note,
    this.way,
    this.onEditAbout,
  });

  final VisibilityField field;

  /// What the personal home saved.
  final MyVisibility visibility;

  /// A pill was tapped, the chosen one included.
  final ValueChanged<VisibilityAudience> onPick;

  /// Asked in the person's words in place of the part's name.
  final String? question;

  /// Whom the choice does not concern, under the dial.
  final String? note;

  /// Where the [note] is explained: the button under it.
  final MeNoteWay? way;

  /// About me only: write the profession and bio.
  final VoidCallback? onEditAbout;

  /// The audiences from narrow to wide.
  List<VisibilityAudience> get _audiences =>
      [...field.allowedAudiences]
        ..sort((a, b) => a.breadth.compareTo(b.breadth));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = MeTokens.of(context);
    final text = Theme.of(context).textTheme;
    final choice = visibility.of(field);
    final about = [
      visibility.profession,
      visibility.bio,
    ].where((s) => s.isNotEmpty).join(' · ');
    final quiet = text.bodySmall?.copyWith(color: t.secondaryText);
    // On a phone the answers begin at the page's edge: two lines of them instead of one under the other.
    final under = WindowClass.of(context).atLeast(WindowClass.medium) ? MeLayout.faceSize + MeSpace.s3 : 0.0;
    return Padding(
      key: ValueKey('visibility-field-${field.wire}'),
      padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4, vertical: MeSpace.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              MeFace.sign(visibilityFieldIcon(field)),
              const SizedBox(width: MeSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      question ?? visibilityFieldLabel(l10n, field),
                      style: text.bodyLarge?.copyWith(color: t.text),
                    ),
                    if (onEditAbout != null)
                      Text(
                        about.isEmpty ? l10n.visibilityAboutEmpty : about,
                        key: const ValueKey('me-audience-about-text'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: quiet,
                      ),
                  ],
                ),
              ),
              if (onEditAbout case final edit?)
                IconButton(
                  key: const ValueKey('visibility-about-edit'),
                  tooltip: l10n.visibilityAboutMe,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: edit,
                ),
            ],
          ),
          Padding(
            padding: EdgeInsetsDirectional.only(start: under, top: MeSpace.s1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: MeSpace.s1,
              children: [
                MeDial<VisibilityAudience>(
                  key: ValueKey('me-audience-${field.wire}'),
                  id: 'me-audience-${field.wire}',
                  options: [
                    for (final audience in _audiences)
                      MeDialOption(audience, audienceLabel(l10n, audience), audienceIcon(audience)),
                  ],
                  selected: choice.audience,
                  onSelected: onPick,
                ),
                if (choice.audience == VisibilityAudience.chosenSpaces)
                  Text(
                    audienceSummary(l10n, choice),
                    key: ValueKey('me-audience-${field.wire}-places'),
                    style: quiet,
                  ),
                if (note case final words?)
                  Text(words, key: ValueKey('me-audience-note-${field.wire}'), style: quiet),
                if (way case (:final label, :final key, :final go))
                  TextButton(key: key, onPressed: go, child: Text(label)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
