// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The parts of the stored designs that are saved each on its own: a document in one language with its bands and its
// layout, one text of the business in one language, and the place of the address. Two people who change different parts
// do not meet; two who change the same one are asked. The server has the same list (document_design_part).
import 'dart:convert';

import 'package:flutter/foundation.dart' show immutable;

import '../../../core/failure/saved_as_seen.dart';
import 'address_window.dart';
import 'invoice_pdf_template.dart';
import 'report_kind.dart';
import 'report_template_assembly.dart' show reportDraftKey;

/// What a part of the designs is.
enum DesignPartSort { document, text, addressWindow }

/// One part of the stored designs, by the name the save gives it.
@immutable
class DesignPart {
  /// The document [name] in [lang]; '' is the default language.
  const DesignPart.document(this.lang, this.name) : sort = DesignPartSort.document;

  /// The text of the business with the key [name] in [lang].
  const DesignPart.text(this.lang, this.name) : sort = DesignPartSort.text;

  /// Where the recipient sits for a window envelope.
  const DesignPart.addressWindow() : sort = DesignPartSort.addressWindow, lang = '', name = '';

  /// The part [id] names, or null when this app knows none of that name.
  static DesignPart? fromId(String id) {
    if (id == InvoicePdfTemplate.keyAddressWindow) return const DesignPart.addressWindow();
    final [sort, ...rest] = id.split(':');
    if (rest.length < 2) return null;
    final name = rest.skip(1).join(':');
    return switch (sort) {
      _document when _kindOf(name) != null => DesignPart.document(rest.first, name),
      _text => DesignPart.text(rest.first, name),
      _ => null,
    };
  }

  /// The document whose draft the report editor keeps under [key] ([draftKey]).
  static DesignPart ofDraftKey(String key) => switch (key.split('|')) {
    [final lang, final document] => DesignPart.document(lang, document),
    _ => DesignPart.document('', key),
  };

  static const _document = 'design';
  static const _text = 'text';

  /// The words of a document in a save: its bands, and its layout beside them.
  static const _layout = 'layout';
  static const _words = ['header', 'body', 'footer', 'continuation', _layout];

  final DesignPartSort sort;

  /// The language it is made for; '' is the default one.
  final String lang;

  /// The id of the document, or the key of the text.
  final String name;

  /// The name of this part in a save and in its refusal.
  String get id => switch (sort) {
    DesignPartSort.document => '$_document:$lang:$name',
    DesignPartSort.text => '$_text:$lang:$name',
    DesignPartSort.addressWindow => InvoicePdfTemplate.keyAddressWindow,
  };

  /// The key under which the report editor keeps the draft of this document.
  String get draftKey => reportDraftKey(lang, name);

  static ReportKind? _kindOf(String id) => reportKindById(id, reminderLevels: kMaxReminderLevels);

  /// The designs of the language of this part.
  InvoicePdfTemplate _ownOf(InvoicePdfTemplate designs) =>
      lang.isEmpty ? designs : designs.translations[lang] ?? InvoicePdfTemplate.empty;

  /// What [designs] have for this part: of a document its bands and its layout by name, those that say something; the
  /// text; the place. Null when there is nothing.
  Object? of(InvoicePdfTemplate designs) {
    final own = _ownOf(designs);
    switch (sort) {
      case DesignPartSort.document:
        final said = {...bandsOf(own, _kindOf(name)!).toJson(), _layout: own.layouts[name] ?? ''}
          ..removeWhere((_, words) => words.isEmpty);
        return said.isEmpty ? null : said;
      case DesignPartSort.text:
        return own.texts[name];
      case DesignPartSort.addressWindow:
        return designs.addressWindow == null ? null : addressWindowWire(designs.addressWindow!);
    }
  }

  /// [designs] with this part saying [value], as [of] writes it.
  InvoicePdfTemplate put(InvoicePdfTemplate designs, Object? value) {
    if (sort == DesignPartSort.addressWindow) {
      return designs.copyWith(addressWindow: () => addressWindowFromWire(value is String ? value : null));
    }
    final own = _ownOf(designs);
    final InvoicePdfTemplate next;
    if (sort == DesignPartSort.document) {
      final words = value is Map ? value.cast<String, dynamic>() : const <String, dynamic>{};
      final kind = _kindOf(name)!;
      final layout = words[_layout];
      next = withBands(withLayout(own, kind, layout is String ? layout : ''), kind, ReportBands.fromJson(words));
    } else {
      next = own.copyWith(texts: {
        for (final MapEntry(:key, value: text) in own.texts.entries)
          if (key != name) key: text,
        if (value is String) name: value,
      });
    }
    return lang.isEmpty ? next : designs.withTranslation(lang, next);
  }

  /// [value] of a part in the form in which two of them are the same: nothing, null and an empty text are one. The one
  /// place of the app that says so; the server has document_design_plain.
  static String? compared(Object? value) {
    if (value is Map) {
      final said = {
        for (final word in _words)
          if (value[word] case final String text when text.isNotEmpty) word: text,
      };
      return said.isEmpty ? null : jsonEncode(said);
    }
    return value is String && value.isNotEmpty ? value : null;
  }

  @override
  bool operator ==(Object other) => other is DesignPart && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => id;
}

/// [designs] with the parts that [changes] name.
InvoicePdfTemplate withChangedParts(InvoicePdfTemplate designs, SeenChanges changes) {
  var next = designs;
  for (final MapEntry(key: id, :value) in changes.changed.entries) {
    next = DesignPart.fromId(id)?.put(next, value) ?? next;
  }
  return next;
}
