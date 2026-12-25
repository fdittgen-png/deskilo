// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the app asks the registry of the kinds of activity (session_variants.g.dart, written from the migration that holds the
// rows): by code, and never a row that is switched off. This file is pure.
import 'session_variants.g.dart';

/// The kind of activity [code] names; null for none, for a code this app does not know and for one that is switched off, so
/// that whoever asks keeps the word and the offer of the product. [variants] is the registry, another one only in a test.
SessionVariant? sessionVariantOf(String? code, {Map<String, SessionVariant> variants = sessionVariants}) {
  final variant = variants[code];
  return variant != null && variant.active ? variant : null;
}
