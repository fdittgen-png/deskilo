// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a quote, an order and an invoice each call the fields they share in the composer, and the keys of those fields.
import 'package:flutter/foundation.dart' show immutable;

/// The words and keys one document kind gives the composer.
@immutable
class DocumentComposerWords {
  const DocumentComposerWords({
    required this.keyPrefix,
    required this.customerHint,
    required this.startLabel,
    required this.startKey,
    required this.endLabel,
    required this.endKey,
    required this.referenceLabel,
    this.orderLabel,
    this.notesLabel,
    this.noCustomers,
  });

  /// The prefix of the keys shared by both kinds (`<prefix>-customer`, `-reference`, `-order`, `-line-editor-<i>`, `-add-line`).
  final String keyPrefix;
  final String customerHint;
  final String startLabel;
  final String startKey;
  final String endLabel;
  final String endKey;
  final String referenceLabel;

  /// The buyer's order field's label, or null where the document is the order itself (#4623).
  final String? orderLabel;

  /// The notes field's label, or null where the document has no notes.
  final String? notesLabel;

  /// What to say instead of the customer field when there is nobody to choose or to add, or null for an empty field.
  final String? noCustomers;
}
