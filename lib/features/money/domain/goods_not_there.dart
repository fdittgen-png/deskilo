// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/codes/dk_code.dart';
import '../../../core/failure/app_failure.dart';
import 'deposit_refusal.dart' show voidRefusalSaid;

/// The goods and the place a refused cancellation of a credit note names, when they went out again but no longer lie where
/// the credit note brought them; null for any other [refusal], which the person reads in its own words.
({String goods, String place})? goodsNotThere(Refusal refusal) =>
    switch (refusal.code == DkCode.dki04 ? voidRefusalSaid(refusal.details ?? '') : null) {
      {'reason': 'goods_not_there', 'goods': final String goods, 'place': final String place} => (goods: goods, place: place),
      _ => null,
    };
