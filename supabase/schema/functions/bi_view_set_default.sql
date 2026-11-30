-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bi_view_set_default(p_workspace_id uuid, p_scope text, p_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.bi_views_gate(p_workspace_id);
  if p_scope is null or p_scope not in ('private', 'workspace') then
    raise exception 'a default is mine or the workspace''s' using errcode = '22023';
  end if;
  if p_scope = 'workspace' and not public.bi_views_team_writer(p_workspace_id) then
    raise exception 'only someone who may share views sets the team''s default view'
      using errcode = '42501';
  end if;
  if p_id is not null and not exists (
       select 1 from public.bi_views v
        where v.id = p_id and v.workspace_id = p_workspace_id and v.scope = p_scope
          and (p_scope = 'workspace' or v.user_id = auth.uid())) then
    raise exception 'not a view you may make the default' using errcode = '42501';
  end if;
  update public.bi_views set is_default = false
   where workspace_id = p_workspace_id and scope = p_scope and is_default
     and (p_scope = 'workspace' or user_id = auth.uid())
     and id is distinct from p_id;
  if p_id is not null then
    update public.bi_views set is_default = true where id = p_id and not is_default;
  end if;
end;
$function$
