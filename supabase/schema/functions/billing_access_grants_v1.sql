-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_access_grants_v1(p_workspace_id uuid, p_subject_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.billing_customers_readable(p_workspace_id) then
    raise exception 'only whoever reads the business''s customers reads their access' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', g.id, 'financial_subject_id', g.financial_subject_id, 'invited_at', g.invited_at,
             'expires_at', g.expires_at, 'accepted_at', g.accepted_at, 'revoked_at', g.revoked_at,
             'revoke_reason', g.revoke_reason,
             'account', case when g.accepted_at is not null then
                          (select nullif(public.profile_full_name(p), '') from public.profiles p where p.id = g.principal_user_id)
                        end)
           order by g.invited_at desc, g.id)
      from public.billing_access_grants g
     where g.workspace_id = p_workspace_id and g.financial_subject_id = p_subject_id), '[]'::jsonb);
end;
$function$
