-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_accounting_journals(p_workspace_id uuid, p_journals jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_problem jsonb;
  v jsonb;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.is_owner_of(p_workspace_id) then
    raise exception 'only an owner sets the accounting journals' using errcode = '42501';
  end if;
  v_problem := public.accounting_journals_problem(coalesce(p_journals, '{}'::jsonb));
  if v_problem is not null then
    raise exception 'the accounting journals are not whole'
      using errcode = '22023', detail = v_problem::text;
  end if;
  update public.workspaces set accounting_journals = coalesce(p_journals, '{}'::jsonb)
   where id = p_workspace_id
  returning accounting_journals into v;
  if v is null then
    raise exception 'no such workspace' using errcode = '42501';
  end if;
  return v;
end;
$function$
