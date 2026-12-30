-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_exemption_grant_v1(p_workspace_id uuid, p_basis text, p_expires_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_row public.counter_exemptions;
begin
  if public.mcp_is_delegated() or not public.is_owner_of(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner grants an exemption from the commissioning');
  end if;
  if char_length(btrim(coalesce(p_basis, ''))) not between 1 and 1000 or p_expires_at is null or p_expires_at <= public.business_now(p_workspace_id) then
    perform public.refuse('DKL02', '{"reason": "exemption"}'::jsonb, 'an exemption names its basis and an expiry still to come');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  insert into public.counter_exemptions (workspace_id, country_code, basis, expires_at, granted_by_member_id)
  select p_workspace_id, w.country_code, btrim(p_basis), p_expires_at, v_me from public.workspaces w where w.id = p_workspace_id
  returning * into v_row;
  return jsonb_build_object('id', v_row.id, 'basis', v_row.basis, 'expires_at', v_row.expires_at, 'granted_at', v_row.granted_at);
end;
$function$
