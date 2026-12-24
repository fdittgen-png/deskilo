// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_task_guide_ui/capture_ports.dart';
import 'package:flutter/widgets.dart';

import '../../../../core/ui/kit/page_title.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/ui_vocabulary.g.dart' show uiLabelKeys;
import '../ui_label_words.dart';

/// The app's own words, for the capture: which message a text on the screen
/// is, in the language the person reads, and what a page's bar calls it.
class AppControlWords implements ControlWords {
  AppLocalizations? _l10n;
  Map<String, String>? _index;

  /// The language the messages are matched in; the index is built again when
  /// it changes.
  AppLocalizations? get localizations => _l10n;

  set localizations(AppLocalizations? l10n) {
    if (identical(l10n, _l10n)) return;
    _l10n = l10n;
    _index = null;
  }

  @override
  String? keyOf(String? text) {
    final l10n = _l10n;
    if (text == null || l10n == null || !uiLabelsLoaded) return null;
    final index = _index ??= () {
      final out = <String, String>{};
      for (final key in uiLabelKeys) {
        final words = uiLabel(l10n, key);
        if (words != null && words.trim().isNotEmpty) {
          out.putIfAbsent(words.trim(), () => key);
        }
      }
      return out;
    }();
    return index[text.trim()];
  }

  @override
  String? titleOf(Widget title) => pageNameOf(title);
}
