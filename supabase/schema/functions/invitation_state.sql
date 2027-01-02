-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invitation_state(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_code text := upper(trim(coalesce(p_code, '')));
  v_ws public.workspaces;
  v_inv public.invitations;
  v_member public.members;
  v_bound_user uuid;
  v_admin boolean := false;
  v_public jsonb;
begin
  if v_code = '' or char_length(v_code) > 64 then
    return jsonb_build_object('state', 'invalid');
  end if;
  select * into v_ws from public.workspaces where invite_code = v_code;
  if not found then
    select * into v_inv from public.invitations where code = v_code;
    if not found then
      if exists (select 1 from public.retired_invite_codes where code = v_code) then
        return jsonb_build_object('state', 'revoked');
      end if;
      return jsonb_build_object('state', 'invalid');
    end if;
    select * into v_ws from public.workspaces where id = v_inv.workspace_id;
    if not found then return jsonb_build_object('state', 'invalid'); end if;
    v_admin := v_inv.is_admin;
  end if;
  v_public := jsonb_build_object(
    'workspace_name', v_ws.name,
    'environment', v_ws.environment,
    'offered_role', case when v_admin then 'admin' else 'member' end);

  select * into v_member from public.members
   where workspace_id = v_ws.id and user_id = auth.uid();
  if found and v_member.status in ('active', 'pending') then
    return v_public || jsonb_build_object('state', 'already_member',
      'workspace_id', v_ws.id, 'member_status', v_member.status);
  end if;
  if found and v_member.status = 'paused' then
    return v_public || jsonb_build_object('state', 'paused',
      'workspace_id', v_ws.id, 'member_status', v_member.status);
  end if;

  if v_inv.id is not null then
    if v_inv.redeemed_at is not null then
      return jsonb_build_object('state',
        case when v_inv.redeemed_by = auth.uid() then 'invalid' else 'wrong_account' end);
    end if;
    if v_inv.expires_at <= now() then
      return jsonb_build_object('state', 'expired');
    end if;
    if v_inv.member_id is not null then
      select user_id into v_bound_user from public.members where id = v_inv.member_id;
      if not found then return jsonb_build_object('state', 'invalid'); end if;
      if v_bound_user is not null and v_bound_user <> auth.uid() then
        return jsonb_build_object('state', 'wrong_account');
      end if;
    end if;
  end if;
  -- Every join lands pending until the validators decide (0052).
  return v_public || jsonb_build_object('state', 'valid', 'requires_approval', true) || public.joining_plan(v_ws.id, v_inv.member_id);
end;
$function$
