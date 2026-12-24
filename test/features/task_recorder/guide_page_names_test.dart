// SPDX-License-Identifier: AGPL-3.0-or-later
//
// R19: a guide calls a page by the page's own title in the reader's language,
// never by its address.
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/domain/page_catalogue.dart';
import 'package:deskilo/features/task_recorder/presentation/guide_host/guide_step_text.dart';
import 'package:deskilo/features/task_recorder/presentation/ui_label_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The name the address of [page] would give, as guides once had it.
String _address(String page) => page
    .split('/')
    .where((part) => part.isNotEmpty)
    .map((part) {
      final words = part.replaceAll('-', ' ');
      return '${words[0].toUpperCase()}${words.substring(1)}';
    })
    .join(' › ');

void main() {
  final pages = uiRoutes.where((p) => !p.contains(':'));
  setUpAll(() async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(uiLabelsReadyProvider.future);
  });

  test('R19 no page of several words is called by its address', () {
    final l10n = lookupAppLocalizations(const Locale('fr'));
    for (final page in pages) {
      final name = guideDestinationLabel(l10n, page);
      expect(name, isNotEmpty, reason: page);
      if (page.lastIndexOf('/') > 0) {
        expect(name, isNot(_address(page)), reason: page);
      }
    }
    expect(
      guideDestinationLabel(l10n, '/money/purchase-orders'),
      l10n.purchaseOrdersTitle,
    );
  });

  test('R19 "another page" is only the page without a title', () {
    final l10n = lookupAppLocalizations(const Locale('de'));
    // page_catalogue_test.dart names them.
    for (final page in pages) {
      expect(
        guideDestinationLabel(l10n, page) == l10n.guidePageUnnamed,
        pageCatalogue.titleOf(page) == null,
        reason: page,
      );
    }
  });
}
