// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1823 — my profession and a few words about me. They live apart from
// the profile row every space mate can read (#1822), so "nobody" can
// mean nobody; who reads them is the About audience on the same card.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/me_kit/me_peek.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../application/me_actions.dart';

/// Edits profession and bio; pops `(profession, bio)` or null.
class AboutMeSheet extends StatefulWidget {
  const AboutMeSheet({super.key, required this.profession, required this.bio});

  final String profession;
  final String bio;

  @override
  State<AboutMeSheet> createState() => _AboutSheetState();
}

class _AboutSheetState extends State<AboutMeSheet> {
  late final _profession = TextEditingController(text: widget.profession);
  late final _bio = TextEditingController(text: widget.bio);

  @override
  void dispose() {
    _profession.dispose();
    _bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MeSheet(
      title: l10n.visibilityAboutMe,
      closeKey: const ValueKey('about-dialog-cancel'),
      button: FilledButton(
        key: const ValueKey('about-save'),
        onPressed: () => Navigator.of(context).pop((_profession.text, _bio.text)),
        child: Text(l10n.commonSave),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4, vertical: MeSpace.s2),
        child: Column(
          spacing: MeSpace.s2,
          children: [
            TextField(
              key: const ValueKey('about-profession'),
              controller: _profession,
              maxLength: AboutLimits.profession,
              decoration: InputDecoration(labelText: l10n.visibilityProfession),
            ),
            TextField(
              key: const ValueKey('about-bio'),
              controller: _bio,
              maxLength: AboutLimits.bio,
              minLines: 2,
              maxLines: 5,
              decoration: InputDecoration(labelText: l10n.visibilityBio),
            ),
          ],
        ),
      ),
    );
  }
}
