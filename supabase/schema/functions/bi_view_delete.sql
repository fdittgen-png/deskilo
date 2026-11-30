-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bi_view_delete(p_workspace_id uuid, p_id uuid, p_expected_revision integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.bi_views;
begin
  perform public.bi_views_gate(p_workspace_id);
  select * into v from public.bi_views
   where id = p_id and workspace_id = p_workspace_id for update;
  if v.id is null
     or (v.scope = 'private' and v.user_id <> auth.uid())
     or (v.scope = 'workspace' and not public.bi_views_team_writer(p_workspace_id)) then
    raise exception 'not a view you may delete' using errcode = '42501';
  end if;
  if coalesce(p_expected_revision, -1) <> v.revision then
    raise exception 'stale view: someone saved it since you read it' using errcode = '40001';
  end if;
  delete from public.bi_views where id = v.id;
end;
$function$
