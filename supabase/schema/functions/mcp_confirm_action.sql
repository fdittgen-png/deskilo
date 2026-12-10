-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_confirm_action(p_confirmation_id uuid, p_accept boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_c public.mcp_action_confirmations;
  v_spec jsonb;
  v_target jsonb;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  if auth.jwt() ? 'client_id' then raise exception 'confirmations are answered in the Deskilo app' using errcode = 'DKN01'; end if;
  select * into v_c from public.mcp_action_confirmations
   where id = p_confirmation_id and local_user_id = auth.uid() for update;
  if v_c.id is null then return jsonb_build_object('status', 'not_found'); end if;
  if v_c.status <> 'pending' then return jsonb_build_object('status', v_c.status); end if;
  if v_c.expires_at <= now() then
    update public.mcp_action_confirmations set status = 'expired' where id = v_c.id;
    return jsonb_build_object('status', 'expired');
  end if;
  if not p_accept then
    update public.mcp_action_confirmations set status = 'declined' where id = v_c.id;
    return jsonb_build_object('status', 'declined');
  end if;
  -- Everything the action will need is checked again now.
  if not exists (select 1 from public.mcp_eligibility_grants
                  where id = v_c.eligibility_grant_id and status = 'active' and expires_at > now()) then
    update public.mcp_action_confirmations set status = 'revoked' where id = v_c.id;
    return jsonb_build_object('status', 'revoked');
  end if;
  perform public.my_active_member(v_c.workspace_id);
  v_spec := public.mcp_operation_catalogue()->'operations'->v_c.operation;
  if v_spec->>'authority' = 'permission'
     and not public.has_permission(v_c.workspace_id, v_spec->>'permission') then
    update public.mcp_action_confirmations set status = 'revoked' where id = v_c.id;
    return jsonb_build_object('status', 'revoked');
  end if;
  -- A target that can no longer be read (its operation now refuses the
  -- arguments) has changed as far as this confirmation is concerned.
  begin
    v_target := public.mcp_target_of(v_c.workspace_id, v_c.operation, v_c.preview->'arguments');
  exception when sqlstate 'DKS01' or insufficient_privilege or invalid_parameter_value
                 or invalid_text_representation or sqlstate 'DKS02'
                 -- #4647 -- arguments now refused: the target has changed
                 or sqlstate 'DKP03' or sqlstate 'DKP04' or sqlstate 'DKP05' or sqlstate 'DKP06' or sqlstate 'DKP07' or sqlstate 'DKP08' then
    v_target := null;
  end;
  if coalesce(v_target->>'revision', '') <> v_c.target_revision then
    update public.mcp_action_confirmations set status = 'revoked' where id = v_c.id;
    return jsonb_build_object('status', 'target_changed');
  end if;
  update public.mcp_action_confirmations set status = 'acknowledged', acknowledged_at = now()
   where id = v_c.id;
  return jsonb_build_object('status', 'acknowledged');
end;
$function$
