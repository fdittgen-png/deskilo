// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one line by which another page leads to the books.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';

/// Opens the page of the books.
class BooksLinkTile extends StatelessWidget {
  const BooksLinkTile({super.key});

  @override
  Widget build(BuildContext context) => ListTile(
    key: const ValueKey('books-link'),
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.menu_book_outlined),
    title: Text(context.l10n.bookChartPageTitle),
    subtitle: Text(context.l10n.booksLinkText),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => context.push(Routes.bookChart),
  );
}
