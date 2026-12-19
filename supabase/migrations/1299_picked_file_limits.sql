-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (four settings; no table, function or row changes)
--
-- The largest file each import a person picks or drops reads (#5145). The app sizes the file before it reads a byte
-- of it and refuses a larger one whole with its reason; until now these four kinds had no limit:
--   * workspace.restore_max_bytes          a configuration restore, 10 MiB (64 KiB .. 50 MiB)
--   * einvoice.inbox_max_bytes             a supplier e-invoice received in the inbox, 10 MiB (64 KiB .. 50 MiB)
--   * reports.design_import_max_bytes      a report design or layout file, 2 MiB (64 KiB .. 10 MiB)
--   * assets.valuation_import_max_bytes    a file of the accountant's valuations, 2 MiB (64 KiB .. 10 MiB)
-- Platform settings, as the bank statement's bank.import_max_bytes is; edited in the platform settings.

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('workspace.restore_max_bytes', 'int', '10485760'::jsonb, 65536, 52428800, 'bytes', 'business', array['platform'], 'workspaceSettings', null, true, null, 'workspace restore (#5145)', 'The largest configuration file a restore reads, in bytes. A larger file is refused before a byte of it is read, and nothing is restored.'),
('einvoice.inbox_max_bytes', 'int', '10485760'::jsonb, 65536, 52428800, 'bytes', 'billing', array['platform'], 'workspaceSettings', null, true, null, 'supplier e-invoice inbox (#5145)', 'The largest supplier e-invoice file the inbox reads, in bytes. A larger file is refused before a byte of it is read, and nothing is received.'),
('reports.design_import_max_bytes', 'int', '2097152'::jsonb, 65536, 10485760, 'bytes', 'billing', array['platform'], 'workspaceSettings', null, true, null, 'report design import (#5145)', 'The largest report design or layout file an import reads, in bytes. A larger file is refused before a byte of it is read, and the design is not changed.'),
('assets.valuation_import_max_bytes', 'int', '2097152'::jsonb, 65536, 10485760, 'bytes', 'billing', array['platform'], 'workspaceSettings', null, true, null, 'asset valuation import (#5145)', 'The largest file of the accountant''s valuations an import reads, in bytes. A larger file is refused before a byte of it is read, and nothing is imported.')
on conflict (key) do nothing;
-- END GENERATED SEED

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1299);
