// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../text/collation.dart';

/// Lower-case ASCII slug for user-derived export file names (security
/// audit): a workspace or member NAME is free text server-side, so
/// interpolating it raw into a path lets `/` or `..` escape the export
/// directory on the platforms that write via `File(dir/name)`. Every
/// export site slugs through here. An accented letter becomes its plain one:
/// `Relevé` reads `releve`, not `relev`.
String safeFileSlug(String name) {
  final slug = foldForSearch(name).replaceAll(RegExp(r'[^a-z0-9]+'), '-');
  final trimmed = slug.replaceAll(RegExp(r'^-+|-+$'), '');
  return trimmed.isEmpty ? 'export' : trimmed;
}

/// The name of a printed paper's file: what the [paper] is, whose it is and its [day] ('releve-de-compte-claire-morel-2027-01-04.pdf').
String paperFileName(String paper, {String customer = '', required DateTime day}) =>
    '${safeFileSlug('$paper $customer ${isoDay(day)}')}.pdf';
