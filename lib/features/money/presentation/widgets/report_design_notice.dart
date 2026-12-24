// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line above the bands of the report editor that says whose design they are, as long as the document has no bands of
// its own.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/report_kind.dart';
import '../../domain/report_letter_layouts.dart' show isPersonFacingKind;
import '../../providers/money_workspace_seam.dart' show currentWorkspaceProvider, enabledFeaturesSyncProvider;
import '../printed_design.dart';
import 'report_draft_actions.dart';

/// Whose design the page shows while a document has no bands of its own.
enum ReportDesignSource {
  /// The bands the app ships.
  standard,

  /// The design of the default language.
  language,

  /// The letter layout the app ships.
  letter,

  /// The design of the invoice, for a proforma.
  invoice,

  /// The document's own layout prints; the bands on the page stand behind it.
  layout,

  /// Every band was emptied, so that nothing on the page prints.
  emptied,
}

/// Says whose design the open document shows.
mixin ReportDesignSources on ReportDraftActions {
  /// Whose design stands on the page, or null when the bands on it are the document's own.
  ReportDesignSource? get editorDesignSource {
    final draft = editorHistory.current;
    if (editorHasOwnBands(draft)) return null;
    if (editorHasOwnLayout(draft)) return ReportDesignSource.layout;
    if (editorEmptied) return ReportDesignSource.emptied;
    final design = printedDesignOf(
      editorAssemble(editorReminderLevels),
      editorDoc,
      language: editorLang,
      features: ref.read(enabledFeaturesSyncProvider),
      countryCode: ref.read(currentWorkspaceProvider).value?.countryCode ?? '',
      l10n: editorWords,
    );
    // The till's shipped layouts are no letters: for them the standard is said.
    if (design is LayoutDesign && !design.own && isPersonFacingKind(editorDoc)) return ReportDesignSource.letter;
    if (design.own && editorKind.slot is ReportProformaSlot && !editorOverridden('')) return ReportDesignSource.invoice;
    return editorLang.isEmpty ? ReportDesignSource.standard : ReportDesignSource.language;
  }
}

/// One line of text that says what [source] means for the person who edits.
class ReportDesignNotice extends StatelessWidget {
  const ReportDesignNotice({required this.source, super.key});

  final ReportDesignSource source;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Text(
        key: const ValueKey('report-design-notice'),
        switch (source) {
          ReportDesignSource.standard => l10n.reportDesignNoticeStandard,
          ReportDesignSource.language => l10n.reportDesignNoticeLanguage,
          ReportDesignSource.letter => l10n.reportDesignNoticeLetter,
          ReportDesignSource.invoice => l10n.reportDesignNoticeInvoice,
          ReportDesignSource.layout => l10n.reportDesignNoticeLayout,
          ReportDesignSource.emptied => l10n.reportDesignNoticeEmptied,
        },
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}
