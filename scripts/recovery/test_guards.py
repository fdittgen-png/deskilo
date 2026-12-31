# SPDX-License-Identifier: AGPL-3.0-or-later
"""Recovery refuses unsafe targets and corrupt bytes before external mutations."""
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import zipfile

from application import main
from authority import counters_that_stay, dump_selection, no_authority, retained_target_identity, travels
from runtime import Refused, Stack, command, validate_paths
from reporting import public_json
from verify import objects_from_zip


class RecoveryGuards(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name).resolve()
        self.source, self.target = self.root / 'source', self.root / 'target'

    def test_seeded_settings_are_not_account_authority(self):
        class SeededStack:
            def sql(self, query):
                if query.startswith('select tablename'):
                    return 'mcp_limits\nmcp_disclosure_maximum\nmcp_installation_settings\nmcp_connections'
                if 'where enabled' in query or '"mcp_connections"' in query:
                    return '0'
                return '1'
        no_authority(SeededStack())

    def test_real_authority_and_enabled_runtime_still_refuse(self):
        for table in ['mcp_connections', 'mcp_eligibility_grants',
                      'identity_bindings', 'database_administrators', 'platform_admins', 'instance_delegates']:
            class GrantedStack:
                def sql(self, query):
                    return table if query.startswith('select tablename') else '1'
            with self.subTest(table=table), self.assertRaisesRegex(Refused, 'unexpected_authority'):
                no_authority(GrantedStack())
        class EnabledStack:
            def sql(self, query):
                return '' if query.startswith('select tablename') else '1'
        with self.assertRaisesRegex(Refused, 'mcp_runtime_enabled'):
            no_authority(EnabledStack())

    def test_a_backup_leaves_what_belongs_to_the_installation(self):
        tables = ['workspaces', 'members', 'invoices', 'installation_identity', 'identity_bindings',
                  'push_config', 'mcp_runtime', 'mcp_limits', 'mcp_disclosure_maximum',
                  'mcp_installation_settings', 'mcp_connections', 'workspace_mcp_policies',
                  'database_administrators', 'platform_admins', 'instance_owner_claims', 'instance_delegates']
        self.assertEqual([name for name in tables if travels(name)], ['workspaces', 'members', 'invoices'])

    def test_a_counter_stays_behind_with_the_table_it_belongs_to(self):
        owners = {'database_authority_audit_id_seq': 'database_authority_audit', 'mcp_endpoint_probes_id_seq': 'mcp_endpoint_probes',
                  'invoice_match_history_seq_seq': 'invoice_match_history', 'invoice_qrr_seq': None}
        self.assertEqual(counters_that_stay(owners), ['database_authority_audit_id_seq', 'mcp_endpoint_probes_id_seq'])
        chosen = dump_selection(owners)
        self.assertIn('--exclude-table-data=public.database_authority_audit_id_seq', chosen)
        self.assertNotIn('--exclude-table-data=public.invoice_qrr_seq', chosen)

    def test_the_dump_takes_the_accounts_and_never_their_sessions(self):
        chosen = dump_selection({})
        self.assertEqual([a for a in chosen if a.startswith('--table=')],
                         ['--table=public.*', '--table=auth.users', '--table=auth.identities'])
        for name in ['installation_identity', 'push_config', 'mcp_*', 'platform_admins']:
            self.assertIn('--exclude-table-data=public.' + name, chosen)

    def test_changed_target_configuration_fails_readback(self):
        class Target:
            def sql(self, query):
                return '0'
        with patch('authority.identity', return_value='target'), patch('authority.no_authority'), \
                patch('authority.configuration', return_value={'settings': 'own'}):
            retained_target_identity(Target(), 'source', 'target', {'settings': 'own'})
            with self.assertRaisesRegex(Refused, 'target_configuration_changed'):
                retained_target_identity(Target(), 'source', 'target', {'settings': 'lost'})

    def test_dry_run_creates_nothing_and_does_not_start_tools(self):
        with patch('runtime.subprocess.run') as run, patch('builtins.print'):
            self.assertEqual(main(['--source', str(self.source), '--target', str(self.target), '--disposable']), 0)
        run.assert_not_called()
        self.assertEqual(list(self.root.iterdir()), [])

    def test_non_disposable_refused_without_tools(self):
        with patch('runtime.subprocess.run') as run, patch('builtins.print'):
            self.assertEqual(main(['--source', str(self.source), '--target', str(self.target), '--apply']), 1)
        run.assert_not_called()

    def test_missing_target_refused_without_tools(self):
        with patch('runtime.subprocess.run') as run, patch('sys.stderr'), self.assertRaises(SystemExit):
            main(['--source', str(self.source), '--disposable', '--apply'])
        run.assert_not_called()

    def test_wrong_runtime_refused_before_requests(self):
        stack = Stack(self.source, self.root, 'source')
        stack.url = 'http://127.0.0.1:12345'
        with self.assertRaisesRegex(Refused, 'stale_runtime_config'):
            stack.require_context('http://127.0.0.1:54321')

    def test_report_canaries_refuse_publication(self):
        for secret in ['password_canary', 'token_canary', 'credential_canary']:
            output = public_json({'status': 'ready', 'accident': secret}, [secret])
            self.assertNotIn(secret, output)
            self.assertEqual(json.loads(output)['status'], 'failed')

    def test_existing_report_not_overwritten(self):
        report = self.root / 'report.json'
        report.write_text('preserve')
        with patch('builtins.print'):
            self.assertEqual(main(['--source', str(self.source), '--target', str(self.target),
                                   '--disposable', '--report', str(report)]), 1)
        self.assertEqual(report.read_text(), 'preserve')

    def test_same_existing_remote_relative_and_symlink_targets_refused(self):
        existing = self.root / 'existing'
        existing.mkdir()
        link = self.root / 'link'
        link.symlink_to(existing)
        cases = [(str(self.source), str(self.source)),
                 (str(self.source), str(existing)),
                 (str(self.source), 'https://project.supabase.co'),
                 (str(self.source), 'relative'),
                 (str(self.source), str(link / 'new'))]
        for source, target in cases:
            with self.subTest(target=target), self.assertRaises(Refused):
                validate_paths(source, target)

    def test_subprocess_failure_and_timeout_never_echo_canaries(self):
        canary = b'password_token_canary'
        failures = [subprocess.CompletedProcess([], 1, canary, canary),
                    subprocess.TimeoutExpired('test', 1, output=canary)]
        for failure in failures:
            with patch.dict('os.environ', {}, clear=True):
                with patch('runtime.subprocess.run') as run:
                    if isinstance(failure, Exception):
                        run.side_effect = failure
                    else:
                        run.return_value = failure
                    with self.assertRaises(Refused) as caught:
                        command(['unused'])
                    self.assertNotIn(canary.decode(), str(caught.exception))

    def archive(self, *, workspace='tenant', name='files/nested/café.png', damage=False):
        data = b'private bytes'
        manifest = {'format_version': 1, 'workspace_id': workspace,
                    'files': [{'path': path, 'bytes': len(data),
                               'sha256': hashlib.sha256(data).hexdigest()}
                              for path in [name, 'files/same.png']]}
        path = self.root / 'workspace.zip'
        with zipfile.ZipFile(path, 'w') as archive:
            archive.writestr('manifest.json', json.dumps(manifest))
            for item in manifest['files']:
                archive.writestr(item['path'], b'changed bytes' if damage else data)
        return path

    def test_unicode_manifest_bytes_are_preserved_without_extraction(self):
        objects = objects_from_zip(self.archive(), 'tenant')
        self.assertEqual(objects[0], ('tenant/nested/café.png', b'private bytes'))

    def test_tenant_swap_traversal_and_byte_damage_are_refused(self):
        for kwargs in [{'workspace': 'other'}, {'name': 'files/../outside'},
                       {'name': 'files//outside'}, {'name': 'files/./outside'}, {'damage': True}]:
            with self.subTest(kwargs=kwargs), self.assertRaises(Refused):
                objects_from_zip(self.archive(**kwargs), 'tenant')


if __name__ == '__main__':
    unittest.main()
