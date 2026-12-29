// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/data/server_error.dart';

/// Whether [error] is the server's refusal that no goods of the invoice are with its customer any more; anything else that
/// went wrong says nothing about the goods.
bool saysGoodsNotOut(Object error) => (serverErrorDetails(error) ?? '').contains('goods_not_out');
