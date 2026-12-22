#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
# prematch.py <int-ref>  (run inside a worktree) -- the test/lint and test/i18n files that read what this branch changed.
# Rules (measured 30 Nov on #4535's 10 reds and w1034's 4: all caught):
#   * a changed file's basename named in the test (generated l10n files and the health baseline excepted: they name everything)
#   * web/setup*            -> every test naming "web/setup"
#   * lib/l10n/*            -> all of test/i18n
#   * packages/<p>/...      -> every test naming <p>
#   * supabase/migrations/* -> every test naming "supabase/migrations"; supabase/tests/database/* -> naming "supabase/tests/database"
#   * assets/instance/*     -> every test naming "assets/instance"
#   * a lib/ Dart file      -> the whole-lib ratchets that trip most often (ALWAYS_LIB)
#   * a test/ *_test.dart   -> pump_and_settle_budget
#   * a lib/ file whose import or export lines changed -> layering, feature_cycles
#   * any supabase/migrations/* -> refusal_codes, migration_grants, master_upgrade_fixtures
#   * lib/l10n/*.arb -> arb_register, arb_plural; a diff adding onLongPress/onDismissed/Dismissible -> row_action_parity
#   * (Lead, 1 Dec, #4173 leaf 1) a migration adding `create or replace function` -> migration_grants; an ARB diff touching
#     "placeholders" -> arb_formatted_placeholder; a lib/ diff adding a money or number format call -> shared_formatters
import glob, re, subprocess, sys
INT = sys.argv[1]
ALWAYS_LIB = ['wire_literal_compare', 'form_patterns', 'controlled_fields', 'file_length', 'generic_error', 'state_primitives', 'raw_error_text']  # raw_error_text: b5 #3828, 30 Nov
GENERATED = {'CODE_HEALTH_BASELINE.json', 'bundle.json', 'contract.txt'} | {f'app_localizations{s}.dart' for s in ['', '_en', '_de', '_fr', '_es', '_it']}
files = glob.glob('test/lint/*.dart') + glob.glob('test/i18n/*.dart')
txt = {f: open(f, encoding='utf-8', errors='replace').read() for f in files}
changed = subprocess.run(['git', 'diff', INT, '--name-only', '--diff-filter=AMRD', '--'], capture_output=True, text=True).stdout.split()
def naming(s): return {t for t, x in txt.items() if s in x}
def adds_row_gesture(path):
    diff = subprocess.run(['git', 'diff', '--text', INT, '--', path], capture_output=True, text=True).stdout
    return any(l.startswith('+') and not l.startswith('+++') and re.search(r'\b(onLongPress|onDismissed|Dismissible)\b', l) for l in diff.splitlines())

def adds(path, pattern):
    diff = subprocess.run(['git', 'diff', '--text', INT, '--', path], capture_output=True, text=True).stdout
    return any(l.startswith('+') and not l.startswith('+++') and re.search(pattern, l) for l in diff.splitlines())

def imports_changed(path):
    diff = subprocess.run(['git', 'diff', '--text', INT, '--', path], capture_output=True, text=True).stdout
    return any(l[:1] in '+-' and not l.startswith(('+++', '---')) and l[1:].lstrip().startswith(('import ', 'export ')) for l in diff.splitlines())
sel = set()
for f in changed:
    b = f.split('/')[-1]
    if b not in GENERATED: sel |= naming(b)
    if f.startswith('web/setup'): sel |= naming('web/setup')
    if f.startswith('lib/l10n/'): sel |= set(glob.glob('test/i18n/*_test.dart'))
    if f.startswith('packages/'): sel |= naming(f.split('/')[1])
    # any changed migration: the three whole-tree SQL lints that caught #4533's and #4534's reds after a merge (30 Nov)
    if f.startswith('supabase/migrations/'):
        sel |= {'test/lint/refusal_codes_test.dart', 'test/lint/migration_grants_test.dart', 'test/lint/master_upgrade_fixtures_test.dart'}
    for d in ('supabase/migrations', 'supabase/tests/database', 'assets/instance'):
        if f.startswith(d + '/'): sel |= naming(d)
    if f.startswith('lib/') and f.endswith('.dart'): sel |= {f'test/lint/{n}_test.dart' for n in ALWAYS_LIB}
    # a changed import line of a lib/ file: the cross-feature ratchets (b5 lost ~30 min to layering after a merge, 30 Nov)
    if f.startswith('lib/') and f.endswith('.dart') and imports_changed(f): sel |= {'test/lint/layering_test.dart', 'test/lint/feature_cycles_test.dart'}
    if f.startswith('test/') and f.endswith('_test.dart'): sel.add('test/lint/pump_and_settle_budget_test.dart')
    # an edge function's source is carried in assets/instance/bundle.json: rebuild it (#4557)
    if f.startswith('supabase/functions/'): sel.add('test/lint/instance_bundle_test.dart')
    # a Demo test must be on the coverage map (DEMO_COVERAGE.md); #4442's cable test reached r34 without its row
    if (f.startswith('test/core/demo/') or f.startswith('test/ux/demo_')) and f.endswith('_test.dart'): sel.add('test/lint/demo_coverage_test.dart')
    # an ARB file or fragment: the Italian formal register and the int placeholders (they live in test/lint, not test/i18n)
    if f.startswith('lib/l10n/') and f.endswith('.arb'): sel |= {'test/lint/arb_register_test.dart', 'test/lint/arb_plural_test.dart'}
    # a swipe or a long press added: every row action needs its visible twin
    if f.startswith('lib/') and f.endswith('.dart') and adds_row_gesture(f): sel.add('test/lint/row_action_parity_test.dart')
    # a feature added or renamed: every feature needs its Demo scenario (#4533's gate went red on it, 1 Dec)
    # (and the per-country feature golden, and the one-enum-value-per-line count: batch 33's other two gate reds)
    if f == 'lib/features/workspace/domain/workspace_feature.dart':
        sel |= {'test/core/demo/demo_scenarios_test.dart', 'test/parity/vat_forms_availability_parity_test.dart', 'test/tool/project_scale_test.dart',
                # the rest of the flag ritual (Lead, 1 Dec)
                'test/features/workspace/features_screen_test.dart', 'test/lint/setup_levels_contract_test.dart',
                'test/lint/template_field_registry_sql_test.dart', 'test/lint/feature_registry_sql_test.dart', 'test/lint/template_contract_test.dart'}
    # (Lead, 1 Dec) the three omissions of #4173 leaf 1: a restate without its revoke, an amount placeholder that does not say
    # it arrives formatted, a local money() helper
    if f.startswith('supabase/migrations/') and adds(f, r'(?i)create\s+or\s+replace\s+function'): sel.add('test/lint/migration_grants_test.dart')
    if f.startswith('lib/l10n/') and f.endswith('.arb') and adds(f, r'"placeholders"|"type":\s*"(String|int|num|double)"'):
        sel.add('test/i18n/arb_formatted_placeholder_test.dart')
    if f.startswith('lib/') and f.endswith('.dart') and adds(f, r'\b(money|moneyCompact|formatMinor|minorToText|NumberFormat|toStringAsFixed|_percent|q)\s*\('):
        sel.add('test/lint/shared_formatters_test.dart')
    # (Lead, 1 Dec, batch 35 gate) a feature added to the enum or the manifest: the Features screen and what it says of a
    # feature's open work (#4558's new feature turned feature_operation_test red)
    if f == 'lib/features/workspace/domain/workspace_feature.dart' or (
            f.startswith('lib/features/workspace/domain/feature_manifest_') and f.endswith('.dart') and adds(f, r'\S')):
        sel |= {f'test/features/workspace/{n}_test.dart' for n in (
            'feature_operation', 'features_screen', 'feature_switch_rows', 'feature_switch', 'feature_structure', 'workspace_feature')}
for t in sorted(x for x in sel if x.endswith('_test.dart') and glob.glob(x)): print(t)
