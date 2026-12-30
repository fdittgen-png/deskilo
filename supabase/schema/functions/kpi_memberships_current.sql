-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_memberships_current(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'people.active_memberships_current', p_from, p_to);
  v_current boolean := (v_scope ->> 'current')::boolean;
  v_today date := public.workspace_today(p_workspace_id);
  v_people int;
  v_memberships int;
begin
  -- The people are the members whose status is active; the account of a kiosk is a device and nobody.
  -- A membership is one of two things a person has: a plan (members.subscription_pct above 0; 0 is "No plan") or a
  -- studio's membership (a session entitlement of the kind membership) that is active, has begun, is not over and is
  -- not frozen today. Whoever has both counts once. An entitlement with a legacy mark mirrors the plan of the same
  -- person and is not a second membership.
  select count(*),
         count(*) filter (where coalesce(m.subscription_pct, 100) > 0 or exists (
           select 1 from public.session_entitlements e
            where e.workspace_id = m.workspace_id and e.member_id = m.id and e.state = 'active'
              and e.product ->> 'kind' = 'membership' and e.legacy is null
              and e.valid_from <= v_today and (e.valid_until is null or e.valid_until >= v_today)
              and not exists (select 1 from public.session_entitlement_freezes f
                               where f.entitlement_id = e.id and v_today between f.from_date and f.to_date)))
    into v_people, v_memberships
    from public.members m
   where m.workspace_id = p_workspace_id and m.status = 'active' and not m.is_kiosk;
  return jsonb_build_object(
    'kpi', 'people.active_memberships_current', 'version', 2,
    'from', p_from, 'to', p_to,
    'value', v_memberships, 'count', v_memberships, 'people', v_people, 'currency', '',
    'quality', case when v_current then '[]'::jsonb else '["not_recorded"]'::jsonb end,
    'reasons', case when v_current then '[]'::jsonb else '["current_state"]'::jsonb end,
    'computed_at', public.business_now(p_workspace_id));
end
$function$
