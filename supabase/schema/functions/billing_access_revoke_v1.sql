-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_access_revoke_v1(p_grant_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_g public.billing_access_grants;
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select g.* into v_g from public.billing_access_grants g where g.id = p_grant_id for update;
  if v_g.id is null then
    raise exception 'unknown access grant' using errcode = 'DKH03';
  end if;
  if v_g.principal_user_id is distinct from auth.uid() then
    perform public.billing_manage_guard(v_g.workspace_id);
  end if;
  if v_g.revoked_at is not null then
    return jsonb_build_object('grant_id', v_g.id, 'revoked_at', v_g.revoked_at, 'replayed', true);
  end if;
  -- refused, never clipped: the reason is kept as written
  if char_length(btrim(coalesce(p_reason, ''))) > 500 then
    raise exception 'a reason is at most 500 characters' using errcode = 'DKH04';
  end if;
  update public.billing_access_grants
     set revoked_at = now(), revoked_by_user_id = auth.uid(), revoke_reason = btrim(coalesce(p_reason, ''))
   where id = v_g.id
  returning * into v_g;
  return jsonb_build_object('grant_id', v_g.id, 'revoked_at', v_g.revoked_at, 'replayed', false);
end
$function$
