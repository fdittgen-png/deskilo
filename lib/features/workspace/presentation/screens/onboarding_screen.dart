// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/entry_intent.dart';
import '../../../../app/entry_intents.dart';
import '../../../../core/country/country_catalog.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/locale/device_locale.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/page_measure.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/wizard_form_layout.dart';
import '../../../../core/ui/wizard_navigation.dart';
import '../../../../core/ui/wizard_progress.dart';
import '../../../../core/ui/wizard_scaffold.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../auth/providers/sign_out.dart';
import '../../../directory/presentation/account_portal_entry.dart';
import '../../application/creation_intent.dart';
import '../../application/pending_invitation.dart';
import '../../application/start_workspace.dart';
import '../../domain/template_outline.dart';
import '../../domain/workspace_template.dart';
import '../../providers/workspace_providers.dart';
import '../onboarding_handoff.dart';
import '../widgets/application_requests_entry.dart';
import '../widgets/invitation_join_panel.dart';
import '../widgets/onboarding_creation.dart';
import '../widgets/template_picker.dart';
import 'onboarding/onboarding_confirm_step.dart';
import 'onboarding/onboarding_kept_invitation.dart';
import 'onboarding/onboarding_mode_switch.dart';
import 'onboarding/onboarding_name_step.dart';
import 'onboarding/onboarding_steps.dart';
import 'onboarding/onboarding_template_outline.dart';
import 'onboarding/onboarding_where_step.dart';

/// First-run screen for a signed-in user without a workspace: create one
/// (become owner) or join via invite code (spec §11 onboarding).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.navigation, this.joinFirst = false, this.hostLabel});
  final WizardNavigationController? navigation;

  /// #1652 — the person came with an invitation: Join is selected
  /// directly, with no Create/Join choice in between.
  final bool joinFirst;

  /// #2562 C2c -- the enrolled host this space is created on; only Create.
  final String? hostLabel;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _createFormKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  final _currencyFocus = FocusNode();
  final _timezoneFocus = FocusNode();
  final _currency = TextEditingController();
  final _timezone = TextEditingController();
  // #917/#1636 — one test workspace until its owner chooses otherwise.
  CreationShape _shape = CreationShape.test;
  late String _derivedCurrency, _derivedTimezone;

  /// #1636 — what was last sent, and whether its outcome is unknown.
  CreationIntent? _sent;
  bool _uncertain = false, _intentChanged = false;

  String? _templateId;
  bool _templateResolved = false;

  /// A retry retains the request id, so creation stays idempotent; a
  /// resumed draft brings its own.
  String _requestId = newRequestId();
  final _inviteCode = TextEditingController();
  late String _countryCode;
  bool _joinMode = false;
  bool _busy = false;
  String? _failure;
  final _feedbackKey = GlobalKey();

  int _step = 0;
  final _completed = <int>{};
  final _skipped = <int>{};

  bool _failedWithTemplate = false;

  /// #1660 — the chosen template's outline, read once per template.
  late final _outlines = OnboardingTemplateOutline((id) => ref.read(workspaceStartProvider).outlineOf(id));

  Future<TemplateOutline> _outlineOf(String templateId) =>
      _outlines.of(templateId, onArrived: () { if (mounted) setState(() {}); });

  bool get _templateRefused => _outlines.refuses(_templateId);

  static const _nameStep = onboardingNameStep;
  static const _whereStep = onboardingWhereStep;
  static const _confirmStep = onboardingConfirmStep;

  @override
  void initState() {
    super.initState();
    // #5115 -- a suggestion, or none: the person then picks the country
    final country = ref.read(initialCountryProvider);
    _countryCode = country?.code ?? '';
    _currency.text = _derivedCurrency = country?.currencyCode ?? '';
    _timezone.text = _derivedTimezone = country?.defaultTimezone ?? '';
    // #1652 — the person came to join: Join is selected, not Create.
    _joinMode = widget.hostLabel == null && (widget.joinFirst ||
        ref.read(entryIntentsProvider)?.purpose == EntryPurpose.join);
    if (widget.hostLabel != null) { _templateResolved = true; _skipped.add(2); } // the host's templates are not this server's
    unawaited(_resume());
    _takeArrivedInvitation();
    unawaited(_offerKeptInvitation());
  }

  /// #1652 — the link the app was opened with fills the field; the
  /// person reviews it and joins, or not.
  void _takeArrivedInvitation() {
    final link = ref.read(arrivedInvitationsProvider).take();
    if (link == null) return;
    _joinMode = true;
    _inviteCode.text = link;
  }

  @override
  void didUpdateWidget(covariant OnboardingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The same page, reached again with an invitation errand.
    if (widget.joinFirst && !oldWidget.joinFirst && !_busy) _joinMode = true;
    if (widget.joinFirst) _takeArrivedInvitation();
  }

  /// #1652 — an invitation kept for THIS server across the switch to it
  /// comes back into the field, and Join is selected. Nothing is joined.
  Future<void> _offerKeptInvitation() async {
    final text = await keptInvitationText(ref);
    if (!mounted || text == null || _inviteCode.text.isNotEmpty) return;
    setState(() {
      _joinMode = true;
      _inviteCode.text = text;
    });
  }

  /// #1636 — a creation sent before a restart, by THIS account, whose
  /// answer never arrived: its fields and its request id come back, and
  /// the confirm step says so.
  Future<void> _resume() async {
    final draft = await ref.read(creationDraftsProvider).pending();
    if (draft == null || !mounted) return;
    setState(() {
      _restore(draft.intent);
      _uncertain = true;
      _completed.addAll([_nameStep, _whereStep, 2]);
      _step = _confirmStep;
    });
  }

  void _restore(CreationIntent intent) {
    _sent = intent;
    _requestId = intent.requestId;
    _name.text = intent.name;
    _countryCode = intent.countryCode;
    _currency.text = intent.currencyCode;
    _timezone.text = intent.timezone;
    _shape = intent.shape;
    _templateId = intent.templateId;
    _templateResolved = true;
    _intentChanged = false;
  }

  CreationIntent get _intent => CreationIntent(
        requestId: _requestId,
        name: _name.text,
        countryCode: _countryCode,
        currencyCode: _currency.text,
        timezone: _timezone.text,
        shape: _shape,
        templateId: _templateId,
      );

  @override
  void dispose() {
    for (final owned in <ChangeNotifier>[_nameFocus, _currencyFocus, _timezoneFocus, _name, _currency, _timezone, _inviteCode]) {
      owned.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<String?> Function() action) async {
    if (_busy) return;
    Object? error;
    setState(() { _busy = true; _failure = null; });
    final l10n = context.l10n;
    // #1654 runs the action against a captured context; #1636 keeps the
    // error to tell a template refusal from an unknown outcome, and clears
    // the creation draft once the server confirmed the workspace.
    final succeeded = await runOnboardingAction(context: context, ref: ref,
      navigation: widget.navigation, over: '/setup', action: () async {
        final String? id;
        try {
          id = await action();
        } catch (e, st) {
          // trace-exempt: rethrown with its stack; runGuarded traces it.
          error = e;
          Error.throwWithStackTrace(e, st);
        }
        if (id != null && !_joinMode) await ref.read(creationDraftsProvider).confirmed();
        return id;
      });
    if (!succeeded) {
      if (mounted) {
        final failure = _failureOf(l10n, error);
        setState(() {
          _busy = false;
          _failure = failure.text;
          _failedWithTemplate = _templateId != null && failure.template;
          if (!_joinMode && error != null) _uncertain = !failure.nothingMade;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final target = _feedbackKey.currentContext;
          if (mounted && target != null) Scrollable.ensureVisible(target);
        });
      }
      return;
    }
    if (mounted) setState(() => _busy = false);
  }

  /// What the banner says after a failed action, and what the server's refusal means. #1636 — only the server refusing
  /// the template means nothing was made; #5287 — so does a withdrawn currency, and every typed value stays for another
  /// currency. Any other failure may have created the workspace.
  ({String text, bool template, bool nothingMade}) _failureOf(AppLocalizations l10n, Object? error) {
    final template = error != null && isTemplateRefusal(error);
    final withdrawn = error != null && isCurrencyWithdrawnRefusal(error);
    final text = _joinMode
        ? l10n.workspaceGenericError
        : withdrawn ? l10n.refusalCurrencyWithdrawn : l10n.onboardingUnconfirmed;
    return (text: text, template: template, nothingMade: template || withdrawn);
  }

  // #1656 — the person chose the template's region; each value only when
  // the template carries it.
  void _useRegion(RegionalSuggestion r) {
    _countryCode = r.countryCode ?? _countryCode;
    if (r.currencyCode != null) _currency.text = _derivedCurrency = r.currencyCode!;
    if (r.timezone != null) _timezone.text = _derivedTimezone = r.timezone!;
  }

  bool get _nameValid => isNameable(_name.text);
  bool get _whereValid => CountryCatalog.isKnown(_countryCode) && isPlaceable(
        currencyCode: _currency.text,
        timezone: _timezone.text,
      );

  void _next() {
    final valid = switch (_step) {
      _nameStep => _nameValid,
      _whereStep => _whereValid,
      _ => true,
    };
    if (!valid) {
      _createFormKey.currentState?.validate();
      (_step == _nameStep ? _nameFocus : _currency.text.trim().length != 3
          ? _currencyFocus : _timezoneFocus).requestFocus();
      return;
    }
    _completed.add(_step);
    _skipped.remove(_step);
    _goTo(onboardingStepAfter(_step, hosted: widget.hostLabel != null));
  }

  void _goTo(int step) {
    if (_busy || step == _step || !onboardingStepOpens(step, hosted: widget.hostLabel != null)) return;
    _skipped.remove(step);
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _step = step);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _step != step || _busy) return;
      if (step == _nameStep) _nameFocus.requestFocus();
      if (step == _whereStep) _currencyFocus.requestFocus();
    });
  }

  WizardStepState _stateOf(int step) => onboardingStepState(step, current: _step,
      passed: (completed: _completed, skipped: _skipped), nameValid: _nameValid, whereValid: _whereValid);

  Future<void> _create() async {
    final intent = _intent, start = ref.read(workspaceStartProvider);
    final sent = _sent;
    if (_uncertain && sent != null && !intent.sameMaterial(sent)) {
      setState(() => _intentChanged = true);
      return;
    }
    await _run(() async {
      _sent = intent;
      await ref.read(creationDraftsProvider).sent(intent);
      final result = await start.create(
            name: intent.name,
            countryCode: intent.countryCode,
            currencyCode: intent.currencyCode,
            timezone: intent.timezone,
            requestId: intent.requestId,
            environment: intent.shape.environment,
            withTwin: intent.shape.withTwin,
            templateId: intent.templateId,
            outline: _outlines.valueFor(_templateId),
          );
      return result.outcome == StartOutcome.created ? result.workspaceId : null;
    });
  }

  void _retryAsSent() {
    final sent = _sent;
    if (sent == null || _busy) return;
    setState(() => _restore(sent));
    unawaited(_create());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final signOut = IconButton(
      key: const ValueKey('onboarding-auth-sign-out'),
      icon: const Icon(Icons.logout),
      tooltip: l10n.authSignOut,
      onPressed: _busy ? null : () async => signOutAndForget(ref),
    );
    final modeSwitch = OnboardingModeSwitch(join: _joinMode,
        // recorder-key-exempt: a section, not a control; its segmented button is the control
        onChanged: _busy ? null : (join) => setState(() => _joinMode = join));
    if (_joinMode) {
      return Scaffold(
        appBar: pageBar(context, title: l10n.onboardingTitle,
          actions: [const ApplicationRequestsEntry(), const AccountPortalEntry(), signOut]),
        body: _centered(Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [modeSwitch, const SizedBox(height: AppSpacing.xl),
            InvitationJoinPanel(code: _inviteCode, navigation: widget.navigation)],
        )),
      );
    }
    return WizardNavigation(controller: widget.navigation,
      busy: _busy, hasDraft: _name.text.isNotEmpty || _completed.isNotEmpty,
      discardMessage: l10n.onboardingDiscardDraft,
      onStepBack: _step == 0 ? null : () => _goTo(_step - 1),
      builder: (back) => WizardScaffold(
      leading: Navigator.of(context).canPop() ? BackButton(key: const ValueKey('onboarding-back-button'), onPressed: back) : null,
      scrollForm: true,
      busy: _busy,
      status: _failure == null ? null : _feedback,
      animateStep: true,
      stepStates: [for (var i = 0; i <= _confirmStep; i++) _stateOf(i)],
      formMaxWidth: _step == 2 ? double.infinity : WizardFormLayout.shortFormWidth,
      title: l10n.onboardingTitle,
      actions: [const ApplicationRequestsEntry(), const AccountPortalEntry(), signOut],
      steps: [
        (name: 'name', label: l10n.onboardingStepName),
        (name: 'where', label: l10n.onboardingStepWhere),
        (name: 'start', label: l10n.onboardingStartFrom),
        (name: 'confirm', label: l10n.onboardingStepConfirm),
      ],
      index: _step,
      onStepTap: _busy
          ? null
          : (i) {
              if (onboardingStepReachable(i, current: _step, valid: _nameValid && _whereValid)) _goTo(i);
            },
      onBack: _step == 0 || _busy ? null : back,
      onNext: _busy ? null : _next,
      onFinish: _create,
      finishEnabled: !_busy && !_templateRefused,
      finishKey: const ValueKey('onboarding-create'),
      finishLabel: l10n.onboardingCreateButton,
      body: Form(
        key: _createFormKey,
        child: switch (_step) {
          _nameStep => _nameStepBody(l10n, modeSwitch),
          _whereStep => _whereStepBody(),
          _confirmStep => _confirmStepBody(l10n),
          _ => _startFromStepBody(),
        },
      ),
    ));
  }

  Widget get _feedback => Semantics(key: _feedbackKey, liveRegion: true,
    child: InlineBanner(key: const ValueKey('onboarding-error'),
      icon: Icons.error_outline, text: _failure!));

  Widget _centered(Widget child) => Center(
        child: SingleChildScrollView(
          padding: AppSpacing.xlAll,
          child: FormColumn(child: child),
        ),
      );

  Widget _nameStepBody(AppLocalizations l10n, Widget modeSwitch) => OnboardingNameStep(
        header: switch (widget.hostLabel) { final host? => OnboardingHostLine(host), _ => modeSwitch },
        name: (controller: _name, focus: _nameFocus),
        onEdited: () => setState(() {}),
        onUseSuggested: _busy || !_nameValid || !_whereValid ? null : _useSuggested,
      );

  /// "Use the suggested settings": the name is enough, the place and the template keep their defaults.
  void _useSuggested() {
    _completed.add(_nameStep);
    _skipped.addAll([_whereStep, onboardingStartStep]);
    _goTo(_confirmStep);
  }

  Widget _whereStepBody() => OnboardingWhereStep(
        countryCode: _countryCode,
        onCountry: _setCountry,
        place: (currency: _currency, currencyFocus: _currencyFocus, timezone: _timezone, timezoneFocus: _timezoneFocus),
        shape: _shape,
        onShape: _busy ? null : (shape) => setState(() => _shape = shape),
      );

  void _setCountry(String code) {
    final country = CountryCatalog.lookup(code);
    setState(() {
      _countryCode = code;
      // an unknown code is kept as typed, and changes neither the currency nor the time zone
      if (country == null) return;
      final next = (currency: country.currencyCode, timezone: country.defaultTimezone);
      final place = placeAfterCountry((currency: _currency.text, timezone: _timezone.text),
          derived: (currency: _derivedCurrency, timezone: _derivedTimezone), next: next);
      if (place.currency != _currency.text) _currency.text = place.currency;
      if (place.timezone != _timezone.text) _timezone.text = place.timezone;
      _derivedCurrency = next.currency;
      _derivedTimezone = next.timezone;
    });
  }

  Widget _startFromStepBody() => Consumer(builder: (context, ref, _) {
        _resolveDefaultTemplate(ref);
        return TemplatePicker(
          key: const ValueKey('onboarding-template-picker'),
          selectedId: _templateId,
          onChanged: (id) => setState(() {
            _templateId = id;
            _templateResolved = true;
            _failedWithTemplate = false;
          }),
        );
      });

  void _resolveDefaultTemplate(WidgetRef ref) {
    final list = ref.watch(workspaceTemplatesProvider).value;
    if (!_templateResolved && list != null) {
      _templateResolved = true;
      _templateId =
          list.where((t) => t.key == smallestTemplateKey).map((t) => t.id).firstOrNull;
    }
  }

  Widget _confirmStepBody(AppLocalizations l10n) =>
      Consumer(builder: (context, ref, _) {
        _resolveDefaultTemplate(ref);
        final templates = ref.watch(workspaceTemplatesProvider).value ?? const [];
        final template =
            templates.where((t) => t.id == _templateId).firstOrNull;
        final sent = _sent;
        return OnboardingConfirmStep(
          intent: _intent,
          template: template,
          view: (
            busy: _busy,
            pendingChanged: _uncertain && sent != null ? _intentChanged || !_intent.sameMaterial(sent) : null,
            templatesResolved: _templateResolved,
            offerWithoutTemplate: _failedWithTemplate || _templateRefused,
          ),
          actions: (
            retryAsSent: _retryAsSent,
            useRegion: (regional) => setState(() => _useRegion(regional)),
            createWithoutTemplate: _createWithoutTemplate,
            outlineOf: _outlineOf,
          ),
        );
      });

  void _createWithoutTemplate() {
    setState(() {
      _templateId = null;
      _templateResolved = true;
      _failedWithTemplate = false;
    });
    unawaited(_create());
  }
}
