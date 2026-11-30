-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.hmrc_actor(p_workspace_id uuid, p_purpose text DEFAULT 'work'::text)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
begin
  if auth.uid() is null then raise exception 'not signed in' using errcode = '42501'; end if;
  if public.mcp_is_delegated() then
    raise exception 'an assistant may not file VAT returns' using errcode = '42501';
  end if;
  select * into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me.id is null or not (v_me.is_owner or coalesce(v_me.co_owner, 'none') = 'active') then
    raise exception 'only the owner files VAT declarations' using errcode = '42501';
  end if;
  if coalesce(p_purpose, 'work') <> 'revoke'
     and (not public.feature_effective(p_workspace_id, 'mtdSubmission')
          or not public.feature_effective(p_workspace_id, 'vatDeclarations')) then
    raise exception 'MTD submission is switched off in this space' using errcode = '55000';
  end if;
  if coalesce(p_purpose, 'work') <> 'revoke'
     and not exists (select 1 from public.workspaces w where w.id = p_workspace_id and upper(w.country_code) = 'GB') then
    raise exception 'MTD is for UK spaces' using errcode = '0A000';
  end if;
  return v_me.id;
end;
$function$
