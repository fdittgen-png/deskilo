-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5145 (1205): the largest file each picked import reads. Four int settings in bytes, platform scope, edited by
-- whoever holds workspaceSettings, each with its default and bounds; a platform value is what every space reads, and a
-- value outside the bounds is refused. Rolled back.
begin;
select plan(8);

select is((select count(*)::int from public.setting_definitions
            where key in ('workspace.restore_max_bytes', 'einvoice.inbox_max_bytes',
                          'reports.design_import_max_bytes', 'assets.valuation_import_max_bytes')
              and type = 'int' and unit = 'bytes' and scopes = array['platform']
              and edit_permission = 'workspaceSettings' and editable and min_value = 65536),
          4, 'four byte limits, platform scope, edited with workspaceSettings, none below 64 KiB');

select is(public.setting_value(null, 'workspace.restore_max_bytes'), '10485760'::jsonb, 'a restore reads 10 MiB');
select is(public.setting_value(null, 'einvoice.inbox_max_bytes'), '10485760'::jsonb, 'the inbox reads 10 MiB');
select is(public.setting_value(null, 'reports.design_import_max_bytes'), '2097152'::jsonb, 'a design file 2 MiB');
select is(public.setting_value(null, 'assets.valuation_import_max_bytes'), '2097152'::jsonb, 'a valuation file 2 MiB');

insert into public.setting_values (scope, workspace_id, key, value)
values ('platform', null, 'einvoice.inbox_max_bytes', '1048576'::jsonb);
select is(public.setting_value(gen_random_uuid(), 'einvoice.inbox_max_bytes'), '1048576'::jsonb,
          'a platform value is what every space reads');

select isnt(public.setting_value_problem('int', '1024'::jsonb, d.min_value, d.max_value, d.floor_value, d.choices),
            null, 'a limit below 64 KiB is refused')
  from public.setting_definitions d where d.key = 'reports.design_import_max_bytes';

select ok(public.deskilo_schema_version() >= 1205, 'the version marker reaches 1205');

select * from finish();
rollback;
