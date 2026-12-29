// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/money/domain/goods_with_customer.dart';

/// The Demo does not keep what stays with a customer: it answers as a server without the question, so that cancelling an
/// invoice asks nothing.
class DemoGoodsWithCustomer implements GoodsWithCustomerPort {
  const DemoGoodsWithCustomer();

  @override
  Future<List<GoodsWithCustomer>?> ofInvoice(String workspaceId, String invoiceId) async => null;

  @override
  Future<List<GoodsWithCustomer>?> ofCustomer(String workspaceId, String memberId) async => null;

  @override
  Future<Map<String, Object?>> draftAgain(String workspaceId, String invoiceId) =>
      throw UnsupportedError('the Demo lists no goods to invoice again');
}
