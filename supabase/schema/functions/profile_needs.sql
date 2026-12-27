-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.profile_needs(p_user uuid, p_leaving uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(x.need order by x.place, x.need ->> 'business'), '[]'::jsonb) from (
    select distinct case m.status when 'active' then 1 when 'paused' then 2 else 3 end as place,
           case m.status when 'active' then jsonb_build_object('why', 'member', 'business', w.name)
                         when 'paused' then jsonb_build_object('why', 'paused', 'business', w.name)
                         else jsonb_build_object('why', 'request') end as need
      from public.members m join public.workspaces w on w.id = m.workspace_id
     where m.user_id = p_user and m.status in ('active', 'paused', 'pending') and m.id is distinct from p_leaving
       and not exists (
         select 1 from public.members l
           join public.workspaces lw on lw.id = l.workspace_id
           join public.members a on a.workspace_id = lw.id and a.is_owner and a.status = 'active'
           join public.members b on b.workspace_id = w.id and b.user_id = a.user_id and b.is_owner and b.status = 'active'
          where l.id = p_leaving and lw.pair_id = w.pair_id and lw.id <> w.id and not m.is_owner)
    union all
    select 4, jsonb_build_object('why', 'invoices')
     where exists (select 1 from public.billing_access_grants g
                    where g.principal_user_id = p_user and g.revoked_at is null
                      and not g.financial_subject_id = any (coalesce(public.member_records(p_leaving), '{}')))) x
$function$
