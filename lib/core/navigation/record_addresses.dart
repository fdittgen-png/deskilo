// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:meta/meta.dart';

/// The lists whose records have an address of their own under them (`<list>/<id>`). On a large window such a record is
/// drawn beside its list and by nothing else, so another page opens it with `openRecordFrom` or `openRecordOver`
/// (list_detail_route.dart), never with a plain push.
@visibleForTesting
const recordLists = {
  '/invoices',
  '/invoices/customer',
  '/members',
  '/members/plans',
  '/members/employees',
  '/members/privacy',
  '/money/engagements',
  '/money/orders',
  '/money/projects',
  '/money/purchase-orders/order',
  '/money/purchases/doc',
  '/money/quotes',
  '/money/recurring-costs',
  '/money/suppliers',
};

/// Whether [address] names one record of a list: the list's address and one more part.
bool namesRecord(String address) {
  final path = Uri.parse(address).path;
  final cut = path.lastIndexOf('/');
  return cut > 0 && cut < path.length - 1 && recordLists.contains(path.substring(0, cut));
}
