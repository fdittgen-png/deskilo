// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/money/domain/goods_with_customer.dart';

/// A server of before: it does not know what is with a customer, so cancelling an invoice asks nothing.
class NoGoodsWithCustomer implements GoodsWithCustomerPort {
  const NoGoodsWithCustomer();

  @override
  Future<List<GoodsWithCustomer>?> ofInvoice(String workspaceId, String invoiceId) async => null;

  @override
  Future<List<GoodsWithCustomer>?> ofCustomer(String workspaceId, String memberId) async => null;

  @override
  Future<Map<String, Object?>> draftAgain(String workspaceId, String invoiceId) =>
      throw UnsupportedError('nothing is listed, so nothing is invoiced again');
}
