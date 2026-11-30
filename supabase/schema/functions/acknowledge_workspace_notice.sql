-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.acknowledge_workspace_notice(p_workspace_id uuid, p_version text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_notice public.privacy_notices;
begin
  if auth.uid() is null or not exists (
       select 1 from public.members
        where workspace_id = p_workspace_id and user_id = auth.uid()) then
    raise exception 'only a member acknowledges the notice of a space';
  end if;
  select * into v_notice from public.privacy_notices
   where space_id = p_workspace_id and status = 'published';
  if v_notice.id is null or v_notice.version is distinct from btrim(p_version) then
    raise exception 'that is not the current privacy notice of this space';
  end if;
  insert into public.privacy_notice_acknowledgments (user_id, notice_id)
  values (auth.uid(), v_notice.id)
  on conflict (user_id, notice_id) do nothing;
end $function$
