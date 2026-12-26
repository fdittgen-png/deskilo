// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The stock's camera and tag reader above the lines of a quote or an order. It only reads: what a code means there is asked
// of the server for the document's customer, so nobody needs the right to see the stock.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../money/providers/customer_item_code_providers.dart' show documentCodeScannerProvider;
import '../domain/stock_scan_session.dart';
import '../providers/stock_providers.dart';
import 'stock_scan_bar.dart';
import 'stock_scan_feed.dart';

/// Hands the reader to the documents where the business scans.
final documentCodesFromStock = documentCodeScannerProvider.overrideWith(
  (ref) => ref.watch(stockScanningProvider) ? (onCode) => _DocumentCodeScanner(onCode: onCode) : null,
);

/// The camera and the tag reader; [onCode] hears each code.
class _DocumentCodeScanner extends ConsumerStatefulWidget {
  const _DocumentCodeScanner({required this.onCode});

  final ValueChanged<String> onCode;

  @override
  ConsumerState<_DocumentCodeScanner> createState() => _DocumentCodeScannerState();
}

class _DocumentCodeScannerState extends ConsumerState<_DocumentCodeScanner> {
  late final _feed = _ReadingFeed(ref, (code) => widget.onCode(code));

  @override
  void dispose() {
    _feed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StockScanBar(feed: _feed, onOpenItems: () {}, saysOutcome: false);
}

/// A feed that resolves nothing: it hands every code on as it was read, the same one twice too.
class _ReadingFeed extends StockScanFeed {
  _ReadingFeed(WidgetRef ref, this._onCode)
    : super(resolver: ref.read(stockCodeResolverProvider), workspaceId: '', session: StockScanSession(), onResult: (_) {});

  final ValueChanged<String> _onCode;

  @override
  void scan(String code, {({String? lot, String? expiresOn})? gs1}) => _onCode(code);

  @override
  void readTag(String uid) => _onCode(uid.toUpperCase());
}
