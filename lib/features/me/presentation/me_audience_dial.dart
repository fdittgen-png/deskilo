// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S5 -- one part of the profile and who sees it: its glyph and name (or the question people ask about it), and
// a dial of the audiences this part may have, narrow to wide. Contact details and presence never offer "anyone signed
// in" (#2211). With chosen places the dial says how many; tapping that pill again changes them. About me carries the
// way to write the profession and bio it shows.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/me_kit/me_dial.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/visibility.dart';
import 'visibility_labels.dart';

class MeAudienceDial extends StatelessWidget {
  const MeAudienceDial({
    super.key,
    required this.field,
    required this.visibility,
    required this.onPick,
    this.question,
    this.note,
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
    return Container(
      key: ValueKey('visibility-field-${field.wire}'),
      padding: const EdgeInsets.all(MeSpace.s4),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: MeRadius.cardAll,
        border: Border.all(color: t.decorativeBorder),
        boxShadow: MeElevation.e1(t),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: MeSpace.s10,
                height: MeSpace.s10,
                decoration: BoxDecoration(
                  color: t.accentTint,
                  borderRadius: MeRadius.controlAll,
                ),
                child: Icon(
                  visibilityFieldIcon(field),
                  color: t.accent,
                  size: MeSpace.s5,
                ),
              ),
              const SizedBox(width: MeSpace.s3),
              Expanded(
                child: Text(
                  question ?? visibilityFieldLabel(l10n, field),
                  style: text.titleSmall?.meSelected.copyWith(color: t.text),
                ),
              ),
              if (onEditAbout case final edit?)
                IconButton(
                  key: const ValueKey('visibility-about-edit'),
                  tooltip: l10n.visibilityAboutMe,
                  icon: Icon(Icons.edit_outlined, color: t.accent),
                  onPressed: edit,
                ),
            ],
          ),
          if (onEditAbout != null)
            Padding(
              padding: const EdgeInsets.only(top: MeSpace.s2),
              child: Text(
                about.isEmpty ? l10n.visibilityAboutEmpty : about,
                key: const ValueKey('me-audience-about-text'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.bodySmall?.copyWith(color: t.secondaryText),
              ),
            ),
          const SizedBox(height: MeSpace.s3),
          MeDial<VisibilityAudience>(
            key: ValueKey('me-audience-${field.wire}'),
            id: 'me-audience-${field.wire}',
            options: [
              for (final audience in _audiences)
                MeDialOption(
                  audience,
                  audienceLabel(l10n, audience),
                  audienceIcon(audience),
                ),
            ],
            selected: choice.audience,
            onSelected: onPick,
          ),
          if (choice.audience == VisibilityAudience.chosenSpaces)
            Padding(
              padding: const EdgeInsets.only(top: MeSpace.s2),
              child: Text(
                audienceSummary(l10n, choice),
                key: ValueKey('me-audience-${field.wire}-places'),
                style: text.bodySmall?.copyWith(color: t.secondaryText),
              ),
            ),
          if (note case final words?)
            Padding(
              padding: const EdgeInsets.only(top: MeSpace.s2),
              child: Text(
                words,
                key: ValueKey('me-audience-note-${field.wire}'),
                style: text.bodySmall?.copyWith(color: t.secondaryText),
              ),
            ),
        ],
      ),
    );
  }
}
