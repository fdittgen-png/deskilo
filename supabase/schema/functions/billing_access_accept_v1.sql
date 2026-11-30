-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_access_accept_v1(p_code text)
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
  select g.* into v_g from public.billing_access_grants g
   where g.code = upper(btrim(coalesce(p_code, ''))) for update;
  -- A replay by the account that accepted it answers the same grant.
  if v_g.id is not null and v_g.revoked_at is null and v_g.principal_user_id = auth.uid() then
    return jsonb_build_object('grant_id', v_g.id, 'workspace_id', v_g.workspace_id,
                              'financial_subject_id', v_g.financial_subject_id, 'replayed', true);
  end if;
  if v_g.id is null or v_g.revoked_at is not null or v_g.principal_user_id is not null
     or v_g.expires_at <= now() then
    raise exception 'this invitation cannot be used' using errcode = 'DKH01';
  end if;
  -- An account holds one live grant per subject: a second invitation of the same subject to the same account is
  -- answered by the grant it already holds, and the newer code is spent. Two codes of one subject accepted at once
  -- by one account wait for each other here.
  perform pg_advisory_xact_lock(hashtextextended(
    'billing_access:' || v_g.workspace_id::text || ':' || v_g.financial_subject_id::text || ':' || auth.uid()::text, 0));
  if exists (select 1 from public.billing_access_grants o
              where o.workspace_id = v_g.workspace_id and o.financial_subject_id = v_g.financial_subject_id
                and o.principal_user_id = auth.uid() and o.revoked_at is null) then
    update public.billing_access_grants set revoked_at = now(), revoked_by_user_id = auth.uid(),
           revoke_reason = 'already held by this account'
     where id = v_g.id;
    return (select jsonb_build_object('grant_id', o.id, 'workspace_id', o.workspace_id,
                                      'financial_subject_id', o.financial_subject_id, 'replayed', true)
              from public.billing_access_grants o
             where o.workspace_id = v_g.workspace_id and o.financial_subject_id = v_g.financial_subject_id
               and o.principal_user_id = auth.uid() and o.revoked_at is null);
  end if;
  update public.billing_access_grants set principal_user_id = auth.uid(), accepted_at = now()
   where id = v_g.id;
  return jsonb_build_object('grant_id', v_g.id, 'workspace_id', v_g.workspace_id,
                            'financial_subject_id', v_g.financial_subject_id, 'replayed', false);
end
$function$
