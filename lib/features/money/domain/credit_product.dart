// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1279 — a carnet a workspace sells (0236 `credit_products`).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// Prepaid half-days, spent across months when a member books beyond their
/// subscription; charged once, at the sale.
class CreditProduct implements SystemStamped {
  const CreditProduct({
    required this.id,
    required this.name,
    required this.halfDays,
    required this.priceCents,
    this.validityMonths,
    this.active = true,
    this.vatRateId = '',
    this.system = SystemColumns.none,
  });

  /// #992 — the server's stamp on this row.
  @override
  final SystemColumns system;

  final String id;
  final String name;
  final int halfDays;
  final int priceCents;

  /// Null: the carnet never expires.
  final int? validityMonths;
  final bool active;

  /// The VAT rate its sale is charged with; empty for the default rate of the business.
  final String vatRateId;

  factory CreditProduct.fromRow(Map<String, dynamic> row) => CreditProduct(
        system: SystemColumns.fromRow(row),
        id: row['id'] as String,
        name: row['name'] as String? ?? '',
        halfDays: (row['half_days'] as num).toInt(),
        priceCents: (row['price_cents'] as num?)?.toInt() ?? 0,
        validityMonths: (row['validity_months'] as num?)?.toInt(),
        active: row['active'] as bool? ?? true,
        vatRateId: row['vat_rate_id'] as String? ?? '',
      );
}

/// The seam over carnets. The server decides who may sell and read: the
/// catalogue is RLS like packages; a sale and a balance are guarded RPCs.
abstract class CreditRepository {
  Future<List<CreditProduct>> fetchCreditProducts(String workspaceId);

  Future<void> createCreditProduct(
    String workspaceId, {
    required String name,
    required int halfDays,
    required int priceCents,
    int? validityMonths,
  });

  Future<void> setCreditProductActive(String productId, {required bool active});

  /// #4650 -- corrects [productId]'s name, half-days, price and validity. A carnet already sold keeps what it was sold
  /// with: the sale wrote its half-days and its price on the member's credit.
  Future<void> updateCreditProduct(
    String productId, {
    required String name,
    required int halfDays,
    required int priceCents,
    int? validityMonths,
  });

  /// Sells [productId] to [memberId]; returns the credit's id.
  Future<String> sellCredit(
      String workspaceId, String memberId, String productId);

  /// Half-days [memberId] can still spend [at] that moment, now without one: a carnet that has run out by then no longer
  /// counts.
  Future<int> memberCreditBalance(String memberId, {DateTime? at});
}
