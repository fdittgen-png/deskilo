-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlement_payers(p_workspace_id uuid, p_member_id uuid, p_session_id uuid)
 RETURNS TABLE(entitlement_id uuid, units integer, "position" integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with c as (
    select (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as day, sv.category_id,
           case when public.use_catalogue_on(p_workspace_id)
                then greatest(coalesce(public.price_units_in('hour', s.starts_at, s.ends_at, p_workspace_id), 1), 1) end as hours
      from public.sessions s
      join public.workspaces w on w.id = s.workspace_id
      join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
     where s.workspace_id = p_workspace_id and s.id = p_session_id)
  select e.id, case when e.unit = 'hour' then c.hours else 1 end,
         row_number() over (order by e.valid_until nulls last, e.created_datetime, e.id)::int
    from c, public.session_entitlements e
   where e.workspace_id = p_workspace_id and e.member_id = p_member_id and e.state = 'active'
       and (e.unit = 'session' or (c.hours is not null and e.unit = 'hour'))
       and e.valid_from <= c.day and (e.valid_until is null or e.valid_until >= c.day)
       and (jsonb_array_length(coalesce(e.product -> 'category_ids', '[]'::jsonb)) = 0
            or (c.category_id is not null and e.product -> 'category_ids' ? c.category_id::text))
       and not exists (select 1 from public.session_entitlement_freezes f
                        where f.entitlement_id = e.id and c.day between f.from_date and f.to_date)
       and not exists (select 1 from public.session_place_purchases pp where pp.entitlement_id = e.id and pp.state <> 'paid')
       and not public.session_month_held_back(p_workspace_id, e.id)
       and (case when e.sessions_left is not null
                 then e.sessions_left >= case when e.unit = 'hour' then c.hours else 1 end
                 when (e.product ->> 'quota') is not null
                 then (select coalesce(sum(u.units), 0) from public.session_entitlement_uses u
                        where u.entitlement_id = e.id and u.state = 'used'
                          and date_trunc(e.product ->> 'quota_period', u.period_date)
                              = date_trunc(e.product ->> 'quota_period', c.day::timestamp))
                      + case when e.unit = 'hour' then c.hours else 1 end <= (e.product ->> 'quota')::int
                 else true end)
$function$
