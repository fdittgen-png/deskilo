-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.ensure_system_columns(p_table text)
 RETURNS void
 LANGUAGE plpgsql
AS $function$
declare
  has_created_at boolean;
  has_workspace boolean;
  has_level boolean;
begin
  execute format('alter table public.%I add column if not exists created_datetime timestamptz not null default now()', p_table);
  execute format('alter table public.%I add column if not exists modified_datetime timestamptz not null default now()', p_table);
  execute format('alter table public.%I add column if not exists company_id uuid', p_table);
  execute format('alter table public.%I add column if not exists site_id uuid', p_table);
  execute format('alter table public.%I add column if not exists created_by_user uuid', p_table);
  execute format('alter table public.%I add column if not exists modified_by_user uuid', p_table);
  select exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = p_table and column_name = 'created_at'),
         exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = p_table and column_name = 'workspace_id'),
         exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = p_table and column_name = 'level_id')
    into has_created_at, has_workspace, has_level;
  execute format('alter table public.%I disable trigger user', p_table);
  if has_created_at then
    execute format('update public.%I set created_datetime = created_at, modified_datetime = created_at where created_at is not null and created_datetime > created_at', p_table);
  end if;
  if p_table = 'workspaces' then
    execute 'update public.workspaces set company_id = id where company_id is distinct from id';
  elsif has_workspace then
    execute format('update public.%I set company_id = workspace_id where company_id is distinct from workspace_id', p_table);
  end if;
  if p_table = 'sites' then
    execute 'update public.sites set site_id = id where site_id is distinct from id';
  elsif p_table = 'members' then
    execute 'update public.members set site_id = home_site_id where site_id is distinct from home_site_id';
  elsif has_level then
    execute format('update public.%I t set site_id = l.site_id from public.levels l where l.id = t.level_id and t.site_id is distinct from l.site_id', p_table);
  end if;
  execute format('alter table public.%I enable trigger user', p_table);
  execute format('drop trigger if exists zz_system_columns_stamp on public.%I', p_table);
  execute format('create trigger zz_system_columns_stamp before insert or update on public.%I for each row execute function public.system_columns_stamp()', p_table);
  perform public.ensure_rest_guards(p_table);
  -- The invariants.
  execute format('alter table public.%I drop constraint if exists system_columns_order', p_table);
  execute format('alter table public.%I add constraint system_columns_order check (modified_datetime >= created_datetime)', p_table);
  execute format('alter table public.%I drop constraint if exists system_company_present', p_table);
  if has_workspace or p_table = 'workspaces' then
    execute format('alter table public.%I add constraint system_company_present check (company_id is not null)', p_table);
  end if;
end;
$function$
