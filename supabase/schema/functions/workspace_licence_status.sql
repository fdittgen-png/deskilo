-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_licence_status(p_workspace uuid, p_on date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws public.workspaces;
  v_lic public.workspace_licences;
  v_users int;
  v_subscribers int;
  v_nonprofit boolean;
  v_plan public.licence_plans;
  v_override boolean := false;
  v_on date := coalesce(p_on, public.workspace_today(p_workspace));
begin
  if auth.uid() is null
     or not (public.is_owner_of(p_workspace) or public.is_admin_of(p_workspace)) then
    raise exception 'not allowed to read the licence';
  end if;
  select * into v_ws from public.workspaces where id = p_workspace;
  if v_ws.id is null then raise exception 'unknown workspace'; end if;
  select * into v_lic from public.workspace_licences where workspace_id = p_workspace;

  select count(*), count(*) filter (where m.plan_id is not null)
    into v_users, v_subscribers
    from public.members m
   where m.workspace_id = p_workspace and m.status = 'active' and not m.is_kiosk;
  v_nonprofit := coalesce(v_lic.nonprofit_verified, false)
    and coalesce(v_ws.invoice_legal ->> 'seller_kind', '') = 'association';

  if v_lic.plan_override is not null then
    select * into v_plan from public.licence_plans where code = v_lic.plan_override;
    v_override := v_plan.code is not null;
  end if;
  if v_plan.code is null then
    select * into v_plan
      from public.licence_plans lp
     where (not lp.requires_public or v_ws.visibility = 'public')
       and (not lp.requires_nonprofit or v_nonprofit)
       and (lp.max_users is null or v_users <= lp.max_users)
       and (lp.max_subscribers is null or v_subscribers <= lp.max_subscribers)
       and (lp.free_until is null or v_on <= lp.free_until)
     order by lp.sort
     limit 1;
  end if;
  return jsonb_build_object(
    'plan', v_plan.code,
    'label', v_plan.label,
    'paid', v_plan.paid,
    'monthly_price_cents', v_plan.monthly_price_cents,
    'currency', v_plan.currency,
    'free_until', v_plan.free_until,
    'visibility', v_ws.visibility,
    'visibility_set', v_ws.visibility_set_at is not null,
    'users', v_users,
    'subscribers', v_subscribers,
    'nonprofit_verified', v_nonprofit,
    'override', v_override,
    'paid_until', v_lic.paid_until,
    'evaluated_on', v_on,
    'enforced', false);
end;
$function$
