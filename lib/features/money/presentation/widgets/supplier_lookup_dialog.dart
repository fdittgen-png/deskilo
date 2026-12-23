// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Find by VAT number: the person names the country and the identifier,
// the registry answers, and the answer goes to the form of the customer or
// the supplier for review — never straight to a save. Every way the registry can fail
// keeps what was typed on screen and offers the next step: retry when
// asking again can help, change the input, or go on by hand.
import 'dart:async';

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/parties/party_values.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/country_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/company_lookup.dart';
import '../../domain/party_prefill.dart';
import '../../domain/supplier_prefill.dart';
import '../../providers/company_lookup_providers.dart';
import '../invoice_actions.dart' show workspaceTaxReference;
import 'supplier_save_step.dart' show SupplierLabel, supplierOwnLabel;

/// What the person decided in the lookup dialog.
sealed class PartyLookupOutcome {
  const PartyLookupOutcome();
}

/// Fill the form from the registry's answer and review it.
class PartyLookupReviewed extends PartyLookupOutcome {
  const PartyLookupReviewed(this.prefill);

  final PartyPrefill prefill;
}

/// Go on by hand, keeping what was typed.
class PartyLookupManual extends PartyLookupOutcome {
  const PartyLookupManual({
    required this.countryCode,
    required this.identifier,
  });

  final String countryCode;
  final String identifier;
}

/// Open the supplier that already carries the identifier.
class PartyLookupExisting extends PartyLookupOutcome {
  const PartyLookupExisting(this.supplier);

  final Supplier supplier;
}

/// The words for a registry's answer, shared with the review step.
String supplierLookupStatusText(
  AppLocalizations l10n,
  CompanyLookupResult result,
) => switch (result.validation) {
  IdentifierValidation.validated => l10n.supplierLookupStatusValidated,
  IdentifierValidation.notValidated =>
    result.retrieval == LookupRetrieval.retrieved
        ? l10n.supplierLookupStatusRetrievedNotValidated
        : l10n.supplierLookupStatusCouldNotVerify,
  IdentifierValidation.invalid => l10n.supplierLookupStatusCouldNotVerify,
  IdentifierValidation.unavailable => l10n.supplierLookupStatusUnavailable,
};

/// The name a provider is shown under.
String supplierLookupProviderName(AppLocalizations l10n, String providerId) =>
    providerId == viesProviderId ? l10n.supplierLookupProviderVies : providerId;

/// Opens the lookup for [workspaceId]; null when cancelled. [typed] is what
/// the form already holds: its number and country start the fields, the rest
/// is kept where the registry returns nothing. [existing] is what the
/// duplicate check of a supplier reads; a customer has none. [labelOf] names
/// the one it finds.
Future<PartyLookupOutcome?> showPartyLookupDialog(
  BuildContext context, {
  required String workspaceId,
  required PartyValues typed,
  List<Supplier> existing = const [],
  SupplierLabel labelOf = supplierOwnLabel,
}) => showAppDialog<PartyLookupOutcome>(
  context: context,
  builder: (_) => _PartyLookupDialog(
    workspaceId: workspaceId,
    existing: existing,
    labelOf: labelOf,
    typed: typed,
  ),
);

class _PartyLookupDialog extends ConsumerStatefulWidget {
  const _PartyLookupDialog({
    required this.workspaceId,
    required this.existing,
    required this.labelOf,
    required this.typed,
  });

  final String workspaceId;
  final List<Supplier> existing;
  final SupplierLabel labelOf;
  final PartyValues typed;

  @override
  ConsumerState<_PartyLookupDialog> createState() =>
      _PartyLookupDialogState();
}

/// What the dialog says below the fields after an attempt.
class _Problem {
  const _Problem(this.text, {this.retryable = false, this.existing});

  final String text;

  /// Asking again can change the answer.
  final bool retryable;

  /// A supplier already carries the identifier.
  final Supplier? existing;
}

class _PartyLookupDialogState extends ConsumerState<_PartyLookupDialog> {
  late final FormControllers _fields = FormControllers({
    'identifier': widget.typed.vatId,
  });

  /// What the country lookup holds: a code, or a text that names none.
  late final TextEditingController _countryText = TextEditingController(
    text: widget.typed.address.country.trim().toUpperCase(),
  );
  bool _busy = false;
  String? _identifierError;
  String? _countryError;
  _Problem? _problem;

  /// The country the lookup holds, as a code; null while it is empty. A
  /// country the registries do not cover is kept, and gets its answer.
  String? get _country {
    final code = _countryText.text.trim().toUpperCase();
    return code.isEmpty ? null : code;
  }

  @override
  void dispose() {
    _fields.dispose();
    _countryText.dispose();
    super.dispose();
  }

  /// One place that changes what the dialog shows.
  void _show({
    _Problem? problem,
    String? identifierError,
    String? countryError,
    bool busy = false,
  }) {
    if (!mounted) return;
    setState(() {
      _problem = problem;
      _identifierError = identifierError;
      _countryError = countryError;
      _busy = busy;
    });
    final announced = identifierError ?? countryError ?? problem?.text;
    if (announced != null) {
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          announced,
          Directionality.of(context),
        ),
      );
    }
  }

  PartyLookupManual _manual() => PartyLookupManual(
    countryCode: _country ?? '',
    identifier: _fields.text('identifier'),
  );

  Future<void> _find() async {
    if (_busy) return;
    final l10n = context.l10n;
    final typed = _fields.text('identifier');
    if (typed.isEmpty) {
      _show(identifierError: l10n.supplierLookupIdentifierMissing);
      return;
    }
    // A text that names no country cannot be asked about; the manual path
    // still takes it to the form as it is.
    if (!isKnownOrEmptyCountry(_country ?? '', list: CountryList.postal)) {
      _show(countryError: l10n.masterDataUnlisted);
      return;
    }
    final reference = workspaceTaxReference(ref);
    if (reference == null) {
      _show(problem: _Problem(l10n.workspaceTaxContextNotReady));
      return;
    }
    final identifier = normalizeCompanyIdentifier(
      typed,
      country: _country ?? '',
      reference: reference,
    );
    if (identifier == null) {
      if (_country == null) {
        _show(countryError: l10n.supplierLookupCountryMissing);
      } else {
        _show(identifierError: l10n.supplierLookupIdentifierMalformed);
      }
      return;
    }
    final existing = supplierWithIdentifier(widget.existing, identifier);
    if (existing != null) {
      _show(
        problem: _Problem(
          l10n.supplierLookupDuplicate(widget.labelOf(existing)),
          existing: existing,
        ),
      );
      return;
    }
    await _ask(l10n, CompanyLookupRequest(identifier: identifier));
  }

  Future<void> _ask(AppLocalizations l10n, CompanyLookupRequest request) async {
    final lookup = ref.read(lookupCompanyProvider);
    final capability = lookup.providerFor(request);
    if (capability == null) {
      _show(
        problem: _Problem(
          l10n.supplierLookupUnsupported(
            localizedCountryName(l10n, request.countryCode),
          ),
        ),
      );
      return;
    }
    _show(busy: true);
    final CompanyLookupResult result;
    try {
      result = await lookup(widget.workspaceId, request);
    } on CompanyLookupRefused catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'supplier lookup refused',
        error: e,
        stackTrace: st,
      );
      _show(problem: _Problem(l10n.supplierLookupRefused));
      return;
    }
    if (!mounted) return;
    if (result.canReview) {
      Navigator.of(context).pop(
        PartyLookupReviewed(
          prefillFromLookup(
            request: request,
            result: result,
            capability: capability,
            base: widget.typed,
          ),
        ),
      );
      return;
    }
    _show(
      problem: _Problem(
        _failureText(l10n, request, result),
        retryable: result.isRetryable,
      ),
    );
  }

  static String _failureText(
    AppLocalizations l10n,
    CompanyLookupRequest request,
    CompanyLookupResult result,
  ) => switch (result.retrieval) {
    LookupRetrieval.notFound => l10n.supplierLookupNotFound,
    LookupRetrieval.invalidInput => l10n.supplierLookupInvalidInput,
    LookupRetrieval.unsupported => l10n.supplierLookupUnsupported(
      localizedCountryName(l10n, request.countryCode),
    ),
    LookupRetrieval.timeout => l10n.supplierLookupTimeout,
    LookupRetrieval.throttled => l10n.supplierLookupThrottled,
    LookupRetrieval.unavailable => l10n.supplierLookupUnavailable,
    LookupRetrieval.malformed => l10n.supplierLookupMalformed,
    LookupRetrieval.retrieved ||
    LookupRetrieval.notReturned => supplierLookupStatusText(l10n, result),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final problem = _problem;
    return AlertDialog(
      title: Text(l10n.supplierLookupFind),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.supplierLookupIntro,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const FormGap(),
            // The other party may be anywhere: every country an address may
            // name is offered, so a country no registry covers can be picked
            // and gets its honest answer.
            CountryField(
              controller: _countryText,
              textKey: const ValueKey('supplier-lookup-country'),
              list: CountryList.postal,
              error: _countryError,
              enabled: !_busy,
              onChanged: (_) {
                if (_countryError != null) setState(() => _countryError = null);
              },
            ),
            const FormGap(),
            AppTextField(
              key: const ValueKey('supplier-lookup-identifier'),
              controller: _fields['identifier'],
              label: l10n.billingCustomerVatId,
              helper: l10n.supplierLookupIdentifierHelp,
              error: _identifierError,
              autofocus: true,
              enabled: !_busy,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _find(),
              maxLength: TextLimits.supplierLookupIdentifier,
            ),
            if (_busy) ...[
              const FormGap.small(),
              LinearProgressIndicator(
                key: const ValueKey('supplier-lookup-progress'),
                semanticsLabel: l10n.supplierLookupSearching,
              ),
            ],
            if (problem != null) ...[
              const FormGap(),
              Semantics(
                liveRegion: true,
                child: InlineBanner(
                  key: const ValueKey('supplier-lookup-problem'),
                  icon: problem.existing != null
                      ? Icons.people_outline
                      : Icons.error_outline,
                  severity: problem.existing != null
                      ? InlineBannerSeverity.info
                      : InlineBannerSeverity.error,
                  text: problem.text,
                ),
              ),
            ],
          ],
        ),
      ),
      // The next step lives here, where a dialog keeps it on screen while
      // the fields scroll: go on by hand (with what was typed), open the
      // supplier that already exists, or ask again.
      actions: [
        TextButton(
          key: const ValueKey('supplier-lookup-cancel'),
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        if (problem?.existing case final existing?)
          TextButton(
            key: const ValueKey('supplier-lookup-open-existing'),
            onPressed: () =>
                Navigator.of(context).pop(PartyLookupExisting(existing)),
            child: Text(l10n.supplierLookupOpenExisting),
          )
        else
          TextButton(
            key: const ValueKey('supplier-lookup-manual'),
            onPressed: _busy
                ? null
                : () => Navigator.of(context).pop(_manual()),
            child: Text(
              problem == null
                  ? l10n.supplierLookupEnterManually
                  : l10n.supplierLookupContinueManually,
            ),
          ),
        FilledButton(
          key: const ValueKey('supplier-lookup-find'),
          onPressed: _busy ? null : _find,
          child: Text(
            (problem?.retryable ?? false)
                ? l10n.supplierLookupRetry
                : l10n.supplierLookupFind,
          ),
        ),
      ],
    );
  }
}
