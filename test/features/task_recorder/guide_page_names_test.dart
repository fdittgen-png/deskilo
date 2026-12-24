// SPDX-License-Identifier: AGPL-3.0-or-later
//
// R19: a guide calls a page by the page's own title in the reader's language,
// never by its address.
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/domain/recording_reference.dart';
import 'package:deskilo/features/task_recorder/presentation/guide_host/guide_step_text.dart';
import 'package:deskilo/features/task_recorder/presentation/ui_label_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pages whose title is no single message of the app (it carries a name, or
/// is made of parts). A guide says "another page" there; this list only
/// shrinks.
const _unnamed = {
  '/me/spaces',
  '/me/spaces/manage',
  '/me/data',
  '/me/account',
  '/me/account/connections',
  '/connections',
  '/settings/public-page',
  '/auth',
  '/demo',
  '/app-update',
  '/server-update',
  '/discover/workspace',
  '/account-messages/thread',
  '/me/messages/thread',
  '/me/messages/inquiries',
  '/me/messages/starred',
  '/me/messages/new-group',
  '/me/messages/new',
  '/templates/detail',
  '/task-recorder/guide',
  '/task-recorder/recording',
  '/task-workbench/storyboard',
  '/money/settlement',
  '/account-activity/history',
  '/help/support-bundle',
  '/server/new-instance/first-start',
  '/kiosk-gate',
  '/till/reasons',
  '/till/receipts',
  '/money/purchase-orders/new',
  '/members/managed',
  '/members/privacy',
  '/members/plans',
};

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
  final pages = uiRoutes.where((p) => isGuideDestination(p) && !p.contains(':'));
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

  test('R19 every other page has its own title', () {
    final l10n = lookupAppLocalizations(const Locale('de'));
    final unnamed = [
      for (final page in pages)
        if (guideDestinationLabel(l10n, page) == l10n.guidePageUnnamed) page,
    ];
    expect(unnamed.toSet().difference(_unnamed), isEmpty);
  });
}
