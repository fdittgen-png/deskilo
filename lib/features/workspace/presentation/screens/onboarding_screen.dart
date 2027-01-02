// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/entry_intent.dart';
import '../../../../app/entry_intents.dart';
import '../../../../core/country/country_catalog.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/locale/device_locale.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/wizard_form_layout.dart';
import '../../../../core/ui/wizard_navigation.dart';
import '../../../../core/ui/wizard_scaffold.dart';
import '../../application/creation_intent.dart';
import '../../application/local_needs.dart' show whatStayedOut;
import '../../application/pending_invitation.dart';
import '../../application/start_workspace.dart';
import '../../domain/business_kind.dart';
import '../../domain/business_start.dart';
import '../../domain/business_start_draft.dart';
import '../../domain/business_start_plan.dart';
import '../../domain/ready_made.dart';
import '../../domain/template_outline.dart';
import '../../domain/workspace_template.dart';
import '../../providers/business_kind_providers.dart';
import '../../providers/usual_vat_rates.dart';
import '../../providers/workspace_providers.dart';
import '../../providers/workspace_tax_reference.dart';
import '../creation_left_out.dart';
import '../onboarding_handoff.dart';
import '../widgets/onboarding_creation.dart';
import '../widgets/template_picker.dart';
import 'onboarding/onboarding_actions.dart';
import 'onboarding/onboarding_confirm_step.dart';
import 'onboarding/onboarding_enter.dart';
import 'onboarding/onboarding_failure.dart';
import 'onboarding/onboarding_join_page.dart';
import 'onboarding/onboarding_kept_invitation.dart';
import 'onboarding/onboarding_kind_step.dart';
import 'onboarding/onboarding_mode_switch.dart';
import 'onboarding/onboarding_name_step.dart';
import 'onboarding/onboarding_no_room_page.dart';
import 'onboarding/onboarding_screen_label.dart';
import 'onboarding/onboarding_screens.dart';
import 'onboarding/onboarding_steps.dart';
import 'onboarding/onboarding_template_outline.dart';
import 'onboarding/onboarding_way.dart';
import 'onboarding/onboarding_where_step.dart';
import 'onboarding/onboarding_work_step.dart';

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
  final _countryFocus = FocusNode(), _currencyFocus = FocusNode(), _timezoneFocus = FocusNode();
  final _currency = TextEditingController();
  final _timezone = TextEditingController();
  // #917/#1636 — one test workspace until its owner chooses otherwise.
  CreationShape _shape = CreationShape.test;
  late String _derivedCurrency, _derivedTimezone;

  /// #1636 — what was last sent, and whether its outcome is unknown.
  CreationIntent? _sent;
  bool _uncertain = false, _intentChanged = false;

  /// The plan the business starts from, null for the empty one: nobody gets desks they did not ask for.
  String? _templateId;

  /// A retry retains the request id, so creation stays idempotent; a
  /// resumed draft brings its own.
  String _requestId = newRequestId();
  final _inviteCode = TextEditingController();
  late String _countryCode;
  bool _joinMode = false;
  bool _busy = false;
  OnboardingFailure? _failure;
  final _feedbackKey = GlobalKey();

  final _way = OnboardingWay();

  /// What the person said the business is and does.
  BusinessStartDraft _start = const BusinessStartDraft();

  /// Whether "Next" was pressed without a kind.
  bool _kindMissing = false;

  /// The page the person chose to go to once the business stands; null for its setup guide.
  String? _openNext;

  /// #1660 — the chosen template's outline, read once per template.
  late final _outlines = OnboardingTemplateOutline((id) => ref.read(workspaceStartProvider).outlineOf(id));

  Future<TemplateOutline> _outlineOf(String templateId) =>
      _outlines.of(templateId, onArrived: () { if (mounted) setState(() {}); });

  bool get _templateRefused => _outlines.refuses(_plannedTemplate);

  /// Whether nothing was made from the template that is still the start.
  bool get _refusedWithTemplate => _failure?.means == CreationFailure.nothingMade &&
      _plannedTemplate != null && _plannedTemplate == _sent?.templateId;

  bool get _hosted => widget.hostLabel != null;

  /// The usual VAT rates of the country chosen.
  List<VatRate> get _rates => ref.read(usualVatRatesProvider)(ref, _countryCode);

  /// The country, and whether it has VAT.
  StartPlace get _place => (country: _countryCode, hasVat: _rates.isNotEmpty);

  /// The stored configurations; null while they are not read, and when they cannot be.
  List<WorkspaceTemplate>? get _templates => ref.read(workspaceTemplatesProvider).value;

  /// The screens for what was said so far. While the configurations are not read, a start chosen from them stands.
  List<OnboardingScreenId> get _screens => onboardingScreensOf(_start, _place, hosted: _hosted,
      readyMade: _templates == null ? (_templateId ?? _sent?.templateId) != null : readyMadeFor(_templates, _start.kind).isNotEmpty);

  /// The template that is sent: none where the start is not asked, whatever was chosen before.
  String? get _plannedTemplate => _screens.contains(OnboardingScreenId.plan) ? _templateId : null;

  /// What the kind and the answers come to; null on an enrolled host, without a kind, and until the kinds are read.
  BusinessStartPlan? get _plan {
    final kinds = _hosted ? null : ref.read(businessKindsProvider).value;
    if (kinds == null || !kinds.any((k) => k.code == _start.kind?.code)) return null;
    return planBusinessStart(_start, place: _place, kinds: kinds, rates: _rates);
  }

  @override
  void initState() {
    super.initState();
    // #5115 -- a suggestion, or none: the person then picks the country
    final country = ref.read(initialCountryProvider);
    _countryCode = country?.code ?? '';
    _currency.text = _derivedCurrency = country?.currencyCode ?? '';
    _timezone.text = _derivedTimezone = country?.defaultTimezone ?? '';
    // #1652 — the person came to join: Join is selected, not Create.
    _joinMode = !_hosted && (widget.joinFirst ||
        ref.read(entryIntentsProvider)?.purpose == EntryPurpose.join);
    unawaited(_resume());
    _takeArrivedInvitation();
    unawaited(_offerKeptInvitation());
  }

  /// The link the app was opened with fills the field; the person reviews it and joins, or not.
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

  /// An invitation kept for this server across the switch to it fills the field and selects Join; nothing is joined.
  Future<void> _offerKeptInvitation() async {
    final text = await keptInvitationText(ref);
    if (!mounted || text == null || _inviteCode.text.isNotEmpty) return;
    setState(() {
      _joinMode = true;
      _inviteCode.text = text;
    });
  }

  /// A creation this account sent before a restart: its fields and its request id come back, and the confirm step says that
  /// its answer never arrived, or that nothing was made. A draft without a kind goes on where the kind is asked: nothing can
  /// be sent as it was, and the same request id still makes one business.
  Future<void> _resume() async {
    final draft = await ref.read(creationDraftsProvider).pending();
    if (draft == null || !mounted) return;
    setState(() {
      _restore(draft.intent);
      final whole = _start.kind != null;
      if (!whole) _sent = null;
      _failure = onboardingFailureKept(context.l10n, draft.failure);
      _uncertain = whole && _failure == null;
      _way.resumeAt(whole ? OnboardingScreenId.confirm : OnboardingScreenId.kind, _screens);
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
    _start = intent.start;
    _intentChanged = false;
  }

  CreationIntent get _intent => CreationIntent(
        requestId: _requestId,
        name: _name.text,
        countryCode: _countryCode,
        currencyCode: _currency.text,
        timezone: _timezone.text,
        shape: _shape,
        templateId: _plannedTemplate,
        start: _start,
        // a creation that may have been made is repeated as it was sent
        language: _uncertain ? _sent?.language : context.l10n.localeName,
      );

  @override
  void dispose() {
    for (final owned in <ChangeNotifier>[_nameFocus, _countryFocus, _currencyFocus, _timezoneFocus, _name, _currency, _timezone, _inviteCode]) {
      owned.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<String?> Function() action) async {
    if (_busy) return;
    Object? error;
    setState(() { _busy = true; _failure = null; });
    final l10n = context.l10n;
    // The error tells a template refusal from an unknown outcome; the draft goes once the server confirmed the business.
    final succeeded = await runOnboardingAction(context: context, ref: ref,
      navigation: widget.navigation, over: () => _openNext ?? '/setup', action: () async {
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
        final failure = onboardingFailureOf(l10n, error, earlier: _uncertain);
        if (error is BusinessStartProfileChanged) ref.invalidate(businessKindsProvider);
        setState(() {
          _busy = false;
          _failure = failure;
          if (error != null) _uncertain = failure.means == CreationFailure.open;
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

  /// Takes the region of the chosen template, each value only where the template carries it.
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

  /// The screens where something is missing.
  Set<OnboardingScreenId> get _incomplete => {
        if (!_nameValid) OnboardingScreenId.name,
        if (!_whereValid) OnboardingScreenId.where,
        if (!_hosted && _start.kind == null) OnboardingScreenId.kind,
      };

  /// On to the next screen, or what this one misses.
  void _next() {
    if (!_incomplete.contains(_way.current)) return _move(() => _way.next(_screens));
    if (_way.current == OnboardingScreenId.kind) return _move(() => _kindMissing = true);
    _createFormKey.currentState?.validate();
    final missing = _way.current == OnboardingScreenId.name ? _nameFocus : !CountryCatalog.isKnown(_countryCode) ? _countryFocus
        : _currency.text.trim().length != 3 ? _currencyFocus : _timezoneFocus;
    // away and back: a field that still has the focus asks the page for no typing, and with a screen reader the press
    // on the button has taken the typing away
    missing.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) missing.requestFocus();
    });
  }

  /// Moves to another screen with [move], to its top, and the focus to its first field.
  void _move(VoidCallback move) {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(move);
    final shown = _way.current;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _way.current != shown || _busy) return;
      // the screens share one scroll view: each opens at its top
      if (_createFormKey.currentContext case final form?) Scrollable.maybeOf(form)?.position.jumpTo(0);
      if (shown == OnboardingScreenId.name) _nameFocus.requestFocus();
      if (shown == OnboardingScreenId.where) _countryFocus.requestFocus();
    });
  }

  /// Opens the step tapped, where it can be opened.
  void _open(OnboardingScreenId screen) {
    if (_way.opens(screen, incomplete: _incomplete)) _move(() => _way.open(screen));
  }

  /// Keeps what was said about the business.
  void _setStart(BusinessStartDraft start) => setState(() {
        if (start.kind != _start.kind) _templateId = choiceAfterKind(_templates, _templateId, start.kind);
        _start = start;
        _kindMissing = false;
      });

  Future<void> _create() async {
    final intent = _intent, start = ref.read(workspaceStartProvider), plan = _plan;
    if (!_hosted && plan == null) return; // the kinds are still being read, or the screen says they could not be
    final sent = _sent;
    if (_uncertain && sent != null && !intent.sameMaterial(sent)) {
      setState(() => _intentChanged = true);
      return;
    }
    await _run(() async {
      final id = (await ref.read(creationDraftsProvider).sending(_sent = intent, earlier: _uncertain,
          () => start.create(intent.toCreate(plan?.start), outline: _outlines.valueFor(intent.templateId)))).workspaceId;
      if (id != null && mounted) {
        _openNext = await sayWhatStayedOut(context, whatStayedOut(ref, id, intent.templateId, created: intent.start.kind));
      }
      return id;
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
    final actions = onboardingActions(ref, l10n, busy: _busy);
    final header = switch (widget.hostLabel) {
      final host? => OnboardingHostLine(host),
      // recorder-key-exempt: a section, not a control; its segmented button is the control
      _ => OnboardingModeSwitch(join: _joinMode, onChanged: _busy ? null : (join) => setState(() => _joinMode = join)),
    };
    if (_joinMode) {
      return OnboardingJoinPage(actions: actions, modeSwitch: header, code: _inviteCode, navigation: widget.navigation);
    }
    if (stopsForRoom(ref, sent: _sent != null)) {
      return OnboardingNoRoomPage(actions: actions, header: header);
    }
    // the rates of a country arrive with the reference: the questions follow them
    watchWorkspaceTaxReference(ref);
    if (!_hosted) ref.watch(workspaceTemplatesProvider);
    final kinds = _hosted ? const AsyncData(<BusinessKind>[]) : ref.watch(businessKindsProvider);
    final screens = _screens, index = _way.indexIn(screens);
    return WizardNavigation(controller: widget.navigation,
      busy: _busy, hasDraft: _name.text.isNotEmpty || _way.isUnderWay,
      discardMessage: l10n.onboardingDiscardDraft,
      onStepBack: index == 0 ? null : () => _move(() => _way.back(screens)),
      builder: (back) => WizardScaffold(
      leading: Navigator.of(context).canPop() ? BackButton(key: const ValueKey('onboarding-back-button'), onPressed: back) : null,
      scrollForm: true,
      busy: _busy,
      status: _failure == null ? null : _feedback,
      animateStep: true,
      stepStates: [for (final s in screens) _way.stateOf(s, incomplete: _incomplete)],
      stepsCounted: onboardingScreensCounted(_start, hosted: _hosted),
      formMaxWidth: _way.current == OnboardingScreenId.plan ? double.infinity : WizardFormLayout.shortFormWidth,
      title: l10n.onboardingTitle,
      actions: actions,
      steps: [for (final s in screens) (name: s.name, label: onboardingScreenLabel(l10n, s, places: startsWithPlaces(_start, _place)))],
      index: index,
      onStepTap: _busy ? null : (i) => _open(screens[i]),
      onBack: index == 0 || _busy ? null : back,
      onNext: _busy ? null : _next,
      onFinish: _create,
      finishEnabled: _canCreate(kinds),
      finishKey: const ValueKey('onboarding-create'),
      finishLabel: l10n.onboardingCreateButton,
      body: Form(
        key: _createFormKey,
        child: OnboardingEnter(
          onEnter: _incomplete.contains(_way.current) ? null : _next,
          child: _screenBody(kinds, header),
        ),
      ),
    ));
  }

  /// [builder] once the kinds are read.
  Widget _withKinds(AsyncValue<List<BusinessKind>> kinds, Widget Function(List<BusinessKind>) builder) =>
      OnboardingKinds(kinds: kinds, onRetry: () => ref.invalidate(businessKindsProvider), builder: builder);

  /// Whether everything the creation needs is there.
  bool _canCreate(AsyncValue<List<BusinessKind>> kinds) =>
      !_busy && !_templateRefused && (_hosted || (_plan != null && !kinds.isLoading));

  /// The screen shown.
  Widget _screenBody(AsyncValue<List<BusinessKind>> kinds, Widget header) =>
      switch (_way.current) {
        OnboardingScreenId.name => _nameStepBody(header),
        OnboardingScreenId.where => _whereStepBody(),
        OnboardingScreenId.kind => _withKinds(kinds, (known) =>
            OnboardingKindStep(kinds: known, draft: _start, onDraft: _setStart, missing: _kindMissing)),
        OnboardingScreenId.work =>
          OnboardingWorkStep(draft: _start, place: _place, rates: _rates, onDraft: _setStart),
        OnboardingScreenId.plan => TemplatePicker(key: const ValueKey('onboarding-template-picker'),
            kind: _start.kind, country: _countryCode, places: startsWithPlaces(_start, _place), selectedId: _templateId, onChanged: _setTemplate),
        OnboardingScreenId.confirm =>
          _hosted ? _confirmStepBody() : _withKinds(kinds, (_) => _confirmStepBody()),
      };

  Widget get _feedback => Semantics(key: _feedbackKey, liveRegion: true,
    child: InlineBanner(key: const ValueKey('onboarding-error'),
      icon: Icons.error_outline, text: _failure!.text));

  Widget _nameStepBody(Widget header) => OnboardingNameStep(
        header: header,
        name: (controller: _name, focus: _nameFocus),
        onEdited: () => setState(() {}),
        onUseSuggested: _busy || !_nameValid || !_whereValid
            ? null
            : () => _move(() => _way.useSuggested(_screens)),
      );

  Widget _whereStepBody() => OnboardingWhereStep(
        countryCode: _countryCode,
        onCountry: _setCountry, countryFocus: _countryFocus,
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

  Widget _confirmStepBody() =>
      Consumer(builder: (context, ref, _) {
        final templates = ref.watch(workspaceTemplatesProvider).value ?? const [];
        final template = templates.where((t) => t.id == _plannedTemplate).firstOrNull;
        final sent = _sent;
        return OnboardingConfirmStep(
          intent: _intent,
          template: template,
          plan: _plan,
          view: (
            busy: _busy,
            pendingChanged: _uncertain && sent != null ? _intentChanged || !_intent.sameMaterial(sent) : null,
            offerWithoutTemplate: _refusedWithTemplate || _templateRefused,
          ),
          actions: (
            change: (screen) => _move(() => _way.change(screen)),
            retryAsSent: _retryAsSent,
            useRegion: (regional) => setState(() => _useRegion(regional)),
            createWithoutTemplate: () { _setTemplate(null); unawaited(_create()); },
            outlineOf: _outlineOf,
          ),
        );
      });

  /// Starts from the plan [id], or from the empty one.
  void _setTemplate(String? id) => setState(() => _templateId = id);
}
