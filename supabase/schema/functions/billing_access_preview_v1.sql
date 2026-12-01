-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_access_preview_v1(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_g public.billing_access_grants;
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select g.* into v_g from public.billing_access_grants g where g.code = upper(btrim(coalesce(p_code, '')));
  if v_g.id is null or v_g.revoked_at is not null
     or (v_g.principal_user_id is null and v_g.expires_at <= now())
     or (v_g.principal_user_id is not null and v_g.principal_user_id <> auth.uid()) then
    raise exception 'this invitation cannot be used' using errcode = 'DKH01';
  end if;
  return jsonb_build_object(
    'workspace_name', (select w.name from public.workspaces w where w.id = v_g.workspace_id),
    'billed_as', (select nullif(btrim(concat_ws(' ', nullif(b.company, ''),
                                 nullif(btrim(concat_ws(' ', b.first_name, b.last_name)), ''))), '')
                    from public.billing_parties b where b.member_id = v_g.financial_subject_id),
    'purpose', v_g.purpose,
    'accepted', v_g.principal_user_id is not null,
    'expires_at', v_g.expires_at);
end
$function$
