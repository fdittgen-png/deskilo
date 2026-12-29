// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/backend/backend_settings.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/instance/instance_builder.dart';
import '../../../../core/instance/instance_bundle.dart';
import '../../../../core/instance/instance_bundle_asset.dart';
import '../../../../core/instance/instance_doctor.dart';
import '../../../../core/instance/instance_readiness.dart';
import '../../../../core/instance/management_api.dart';
import '../../../../core/instance/personal_home_probe_provider.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/links/external_hosts.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/wizard_progress.dart';
import '../../../../core/ui/wizard_scaffold.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../auth/providers/sign_out.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../instance_failure_text.dart';
import '../widgets/instance_done_step.dart';
import '../widgets/instance_enrol_step.dart';
import '../widgets/instance_existing_projects.dart';
import '../widgets/instance_network_field.dart';
import '../widgets/instance_owner_claim_field.dart';
import '../widgets/instance_readiness_card.dart';
import '../widgets/instance_run_step.dart';

/// #977 — a new instance for a person who runs a coworking space, not a
/// database: paste one access token, name the project, and the wizard
/// creates it, installs every migration, deploys every function, sets
/// the sign-in rules and points this device at it. Each step is
/// retryable on its own; the token lives in this state and nowhere
/// else.
class NewInstanceScreen extends ConsumerStatefulWidget {
  const NewInstanceScreen({super.key, this.onFinish});

  /// #2343 — what the finish does with the new endpoint when the wizard
  /// runs BEFORE any server exists (the first start of a build without a
  /// default): no workspace to read, no session to sign out, no route to
  /// return to. Null = the in-app wizard, which switches this device.
  final Future<void> Function(BackendEndpoint endpoint)? onFinish;

  @override
  ConsumerState<NewInstanceScreen> createState() => _NewInstanceScreenState();
}

enum _Step { account, project, schema, functions, signIn, enrol, done }

class _NewInstanceScreenState extends ConsumerState<NewInstanceScreen> {
  static const String supabaseUrl = ExternalHosts.supabase;
  static const String tokensUrl = supabaseTokensUrl;

  final _token = TextEditingController();
  final _name = TextEditingController();
  final _ownerEmail = TextEditingController(); // #1829
  final _network = InstanceNetworkController(); // #2561 L3
  _Step _step = _Step.account;
  bool _busy = false;
  String? _error;

  SupabaseManagement? _api;
  List<SupabaseOrganization> _orgs = const [];
  String? _org;
  List<SupabaseProject> _existing = const [];
  String _region = 'eu-west-1';
  String _password = '';
  SupabaseProject? _project;
  InstanceReadiness? _readiness;
  List<String>? _missingFunctions;
  String _status = '';
  InstanceBundle? _bundle;
  InstanceProgress? _progress;
  int _schemaDone = 0;
  bool _schemaInstalled = false;
  bool _functionsDeployed = false;
  bool _signInConfigured = false;
  ({String url, String key})? _endpoint;
  /// #1308 S3 — the doctor's findings; the finish waits for them.
  List<DoctorFinding>? _doctor;

  @override
  void initState() {
    super.initState();
    _password = generateDatabasePassword();
    // #2343 — before the first server there is no workspace to read.
    final workspace = widget.onFinish == null
        ? ref.read(currentWorkspaceProvider).value
        : null;
    _name.text = workspace?.name ?? '';
    _region = defaultRegionFor(workspace?.countryCode ?? '');
  }

  @override
  void dispose() {
    _token.dispose();
    _name.dispose();
    _ownerEmail.dispose();
    _network.dispose();
    super.dispose();
  }

  InstanceBuilder get _builder => InstanceBuilder(_api!);

  /// Runs one step: busy flag, typed failure into [_error], trace.
  Future<bool> _run(String what, Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      return true;
    } on InstanceStepFailure catch (e, st) {
      TraceLogger.instance.warn('instance', '$what failed at ${e.item}',
          error: e, stackTrace: st);
      if (mounted) setState(() => _error = _stepFailed(e.item, e.message));
    } on ManagementApiException catch (e, st) {
      TraceLogger.instance.warn('instance', '$what refused', error: e, stackTrace: st);
      if (mounted) {
        setState(() => _error = e.unauthorized
            ? (context.l10n.instanceTokenRefused)
            : e.message);
      }
    } on Object catch (e, st) {
      TraceLogger.instance.error('instance', '$what failed', error: e, stackTrace: st);
      if (mounted) setState(() => _error = instanceFailureText(context.l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return false;
  }

  String _stepFailed(String item, String message) =>
      InstanceNetworkField.describe(context.l10n, item, message) ??
      context.l10n.instanceStepFailed(item, message);

  Future<void> _checkToken() async {
    final token = _token.text.trim();
    if (token.isEmpty) return;
    _api = ref.read(supabaseManagementFactoryProvider)(token);
    await _run('list organisations', () async {
      final orgs = await _api!.listOrganizations();
      final projects = await _api!.listProjects();
      setState(() {
        _orgs = orgs;
        _org = orgs.length == 1 ? orgs.single.id : _org;
        _existing = projects;
      });
    });
  }

  Future<void> _createProject() async {
    final org = _org;
    if (org == null) return;
    await _run('create project', () async {
      final project = await _builder.createProject(
        organizationId: org,
        name: _name.text.trim(),
        region: _region,
        databasePassword: _password,
        onStatus: (s) {
          if (mounted) setState(() => _status = s);
        },
      );
      setState(() => _project = project);
    });
  }

  Future<void> _useExisting(SupabaseProject project) async {
    await _run('wait for project', () async {
      final ready = await _builder.waitUntilReady(project.ref,
          onStatus: (s) {
        if (mounted) setState(() => _status = s);
      });
      // #1308 — read what the project holds before anything runs on it.
      _bundle ??= await ref.read(instanceBundleLoaderProvider)();
      // #1308 S2 — resume from what the project holds, not from this state.
      final (:readiness, :remaining, :endpoint) =
          await InstanceReadinessCheck(_api!).read(ready, _bundle!);
      setState(() {
        _project = ready;
        _readiness = readiness;
        _endpoint = endpoint;
        _schemaInstalled = readiness.verdict == InstanceReadinessVerdict.current;
        _missingFunctions = remaining?.missingFunctions;
        _functionsDeployed = remaining?.functionsDeployed ?? false;
        _signInConfigured = endpoint != null;
      });
    });
  }

  Future<void> _installSchema() async {
    final ref = _project?.ref;
    if (ref == null) return;
    await _run('install schema', () async {
      _bundle ??= await this.ref.read(instanceBundleLoaderProvider)();
      await _builder.installSchema(ref, _bundle!, skip: _schemaDone == 0 ? null : _schemaDone,
          onProgress: (p) {
        if (mounted) setState(() { _progress = p; _schemaDone = p.done; });
      });
      await _builder.configurePush(ref);
      setState(() => _schemaInstalled = true);
    });
  }

  Future<void> _deployFunctions() async {
    final ref = _project?.ref;
    if (ref == null) return;
    await _run('deploy functions', () async {
      _bundle ??= await this.ref.read(instanceBundleLoaderProvider)();
      await _builder.deployFunctions(ref, _bundle!, only: _missingFunctions,
          onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      });
      setState(() => _functionsDeployed = true);
    });
  }

  Future<void> _configureSignIn() async {
    final ref = _project?.ref;
    if (ref == null) return;
    await _run('configure auth', () async {
      await _builder.recordOwnerClaim(ref, _ownerEmail.text);
      await _builder.declareNetwork(ref, _network.choice, probe: this.ref.read(personalHomeProbeProvider));
      final signIn = instanceAuthPatchForRuntime();
      await _builder.configureAuth(ref, authPatch: signIn);
      await _builder.configureAppUrl(ref, authPatch: signIn);
      final endpoint = await _builder.endpointOf(ref);
      setState(() {
        _signInConfigured = true;
        _endpoint = endpoint;
      });
    });
  }

  Future<void> _useHere() async {
    final endpoint = _endpoint;
    if (endpoint == null) return;
    if (widget.onFinish case final finish?) {
      await _run('use new instance', () async {
        await finish(BackendEndpoint(endpoint.url, endpoint.key));
      });
      return;
    }
    final l10n = context.l10n;
    final ok = await _run('switch device', () async {
      await ref
          .read(activeBackendProvider.notifier)
          .setEndpoint(BackendEndpoint(endpoint.url, endpoint.key));
      await signOutAndForget(ref);
    });
    if (!ok || !mounted) return;
    AppSnack.success(
      context,
      l10n.backendServerSaved,
    );
    context.go(Routes.server);
  }

  bool get _nextEnabled => switch (_step) {
        _Step.account => _org != null && !_busy,
        _Step.project => _project != null && !(_readiness?.blocks ?? false) && !_busy,
        _Step.schema => _schemaInstalled && !_busy,
        _Step.functions => _functionsDeployed && !_busy,
        _Step.signIn => _signInConfigured && !_busy,
        _Step.enrol => !_busy, // #2562 C2a — optional
        _Step.done => false,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final steps = <WizardStepSpec>[
      (name: 'account', label: l10n.instanceStepAccount),
      (name: 'project', label: l10n.instanceStepProject),
      (name: 'schema', label: l10n.instanceStepSchema),
      (name: 'functions', label: l10n.instanceStepFunctions),
      (name: 'signin', label: l10n.instanceStepSignIn),
      (name: 'enrol', label: l10n.instanceStepEnrol),
      (name: 'done', label: l10n.instanceStepDone),
    ];
    return WizardScaffold(
      title: l10n.instanceWizardTitle,
      // #1393 — an instance is a whole DesKilo on its own database, and
      // the bundle is what builds it. The wizard performs that; the
      // guide is where it is explained.
      actions: [
        HelpDot(
          l10n.helpTopicInstances,
          anchor: HelpAnchor.backendHow,
        ),
      ],
      steps: steps,
      index: _step.index,
      nextEnabled: _nextEnabled,
      onNext: _step == _Step.done
          ? null
          : () => setState(() {
                _error = null;
                _step = _Step.values[_step.index + 1];
              }),
      onBack: _step == _Step.account || _busy
          ? null
          : () => setState(() {
                _error = null;
                _step = _Step.values[_step.index - 1];
              }),
      onFinish: _step == _Step.done && _endpoint != null && !_busy ? _useHere : null,
      finishEnabled: _doctor != null && !hasAlarm(_doctor!),
      finishLabel: l10n.instanceUseHere,
      finishKey: const ValueKey('instance-use-here'),
      // #4795 -- the wizard's page standard: the step in the form measure under its steps (listed at the desk,
      // folded into one line on a phone), the frame owning the scroll, a failure said above the step.
      scrollForm: true,
      busy: _busy,
      stepStates: [for (final s in _Step.values) _stateOf(s)],
      status: switch (_error) {
        final error? => Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: InlineBanner(
            key: const ValueKey('instance-error'),
            icon: Icons.error_outline,
            text: error,
          ),
        ),
        null => null,
      },
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._body(l10n),
          if (_busy) ...[
            const FormGap(),
            const LinearProgressIndicator(),
          ],
        ],
      ),
    );
  }

  /// The steps behind are done, the one shown is open, the ones ahead wait for it.
  WizardStepState _stateOf(_Step s) => switch (s.index.compareTo(_step.index)) {
        < 0 => WizardStepState.completed,
        0 => WizardStepState.available,
        _ => WizardStepState.unavailable,
      };

  List<Widget> _body(AppLocalizations l10n) => switch (_step) {
        _Step.account => _account(l10n),
        _Step.project => _projectStep(l10n),
        _Step.schema => [
            InstanceRunStep(
              intro: l10n.instanceInstallSchema(_bundle?.schema.length ?? 0),
              buttonKey: 'instance-install-schema',
              done: _schemaInstalled,
              busy: _busy,
              progress: _progress,
              retry: _schemaDone > 0 && _error != null,
              onRun: _installSchema,
            ),
          ],
        _Step.functions => [
            InstanceRunStep(
              intro: l10n.instanceDeployFunctions(_bundle?.functions.length ?? 0),
              buttonKey: 'instance-deploy-functions',
              done: _functionsDeployed,
              busy: _busy,
              progress: _progress,
              retry: false,
              onRun: _deployFunctions,
            ),
          ],
        _Step.signIn => [
            InstanceOwnerClaimField(controller: _ownerEmail, enabled: !_signInConfigured),
            InstanceNetworkField(controller: _network, enabled: !_signInConfigured),
            InstanceRunStep(
              intro: l10n.instanceSignInExplain,
              buttonKey: 'instance-apply-signin',
              done: _signInConfigured,
              busy: _busy,
              progress: null,
              retry: false,
              onRun: _configureSignIn,
              startLabel: l10n.instanceApplySignIn,
              startIcon: Icons.tune,
            ),
          ],
        _Step.enrol => [InstanceEnrolStep(api: _api!, projectRef: _project!.ref, homes: _existing)],
        _Step.done => _doneStep(l10n),
      };

  List<Widget> _account(AppLocalizations l10n) => [
        WizardText(l10n.instanceTokenReach),
        WizardText(l10n.instanceAccountIntro),
        CopyableLink(supabaseUrl, label: l10n.commonCopy),
        CopyableLink(tokensUrl, label: l10n.commonCopy),
        AppTextField(
          key: const ValueKey('instance-token'),
          controller: _token,
          obscureText: true,
          label: l10n.instanceTokenLabel,
        ),
        const FormGap.small(),
        FilledButton.tonalIcon(
          key: const ValueKey('instance-check-token'),
          onPressed: _busy ? null : _checkToken,
          icon: const Icon(Icons.verified_user_outlined),
          label: Text(l10n.instanceCheckToken),
        ),
        if (_orgs.isNotEmpty) ...[
          const FormGap(),
          WizardText(l10n.instanceOrganisationLabel, style: Theme.of(context).textTheme.labelLarge),
          RadioGroup<String>(
            key: const ValueKey('new-instance-radio-group'),
            groupValue: _org,
            onChanged: (v) => setState(() => _org = v),
            child: Column(
              children: [
                for (final org in _orgs)
                  RadioListTile<String>(
                    key: ValueKey('instance-org-${org.id}'),
                    value: org.id,
                    title: Text(org.name),
                  ),
              ],
            ),
          ),
        ],
      ];

  List<Widget> _projectStep(AppLocalizations l10n) => [
        AppTextField(
          key: const ValueKey('instance-project-name'),
          controller: _name,
          // #2343 — the create button reads this field: with no workspace
          // to prefill it (the first start), typing must enable it.
          onChanged: (_) => setState(() {}),
          label: l10n.instanceProjectName,
        ),
        const FormGap.small(),
        AppDropdownField<String>(
          key: const ValueKey('instance-region'),
          label: l10n.instanceRegion,
          value: _region,
          items: [for (final r in supabaseRegions) (r.code, r.label)],
          onChanged: (v) => setState(() => _region = v ?? _region),
        ),
        const FormGap.small(),
        WizardText(l10n.instanceDatabasePassword),
        CopyableLink(_password, label: l10n.commonCopy),
        FilledButton.icon(
          key: const ValueKey('instance-create-project'),
          onPressed: _busy || _project != null || _name.text.trim().isEmpty
              ? null
              : _createProject,
          icon: const Icon(Icons.add_circle_outline),
          label: Text(l10n.instanceCreateProject),
        ),
        if (_status.isNotEmpty && _project == null)
          WizardText(l10n.instanceProjectStatus(_status)),
        if (_project case final p?)
          WizardText(l10n.instanceProjectReady(p.ref),
              style: Theme.of(context).textTheme.titleSmall),
        if (_readiness case final r?)
          InstanceReadinessCard(
            readiness: r,
            onChooseAnother: () => setState(() {
              _project = _readiness = _missingFunctions = _endpoint = null;
              _schemaInstalled = _functionsDeployed = _signInConfigured = false;
            }),
          ),
        if (_existing.isNotEmpty && _project == null) ...[
          const FormGap(),
          WizardText(l10n.instanceUseExisting, style: Theme.of(context).textTheme.labelLarge),
          InstanceExistingProjects(projects: _existing, onPick: _busy ? null : _useExisting),
        ],
      ];

  List<Widget> _doneStep(AppLocalizations l10n) => [
        InstanceDoneStep(
          endpoint: _endpoint,
          api: _project == null ? null : _api,
          projectRef: _project?.ref,
          onChecked: (f) => setState(() => _doctor = f),
        ),
      ];
}
