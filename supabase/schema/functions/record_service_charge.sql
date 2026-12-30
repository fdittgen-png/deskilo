-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_service_charge(p_workspace_id uuid, p_subject_member_id uuid, p_service_id uuid, p_quantity integer, p_period text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_service public.services;
  v_unit int;
  v_period text;
  v_bill text;
  v_event_id uuid;
  v_vat numeric;
  -- the business's day, read once: month and rate are of the same one
  v_day date := public.workspace_today(p_workspace_id);
begin
  select * into v_actor from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_actor.id is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  -- #2137 -- or whoever holds manageServices, through a role.
  if v_actor.id <> p_subject_member_id and not (v_actor.is_admin or v_actor.is_owner
       or public.has_permission(p_workspace_id, 'manageServices')) then
    raise exception 'only admins may add services for other members' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'services');
  if not exists (
    select 1 from public.members
    where id = p_subject_member_id and workspace_id = p_workspace_id and status = 'active'
  ) then raise exception 'unknown subject member' using errcode = 'DKN04'; end if;

  select * into v_service from public.services
    where id = p_service_id and workspace_id = p_workspace_id;
  if v_service.id is null then
    perform public.refuse('DKG11', '{"field": "service", "reason": "unknown"}'::jsonb, 'unknown service');
  end if;
  if not v_service.active then
    perform public.refuse('DKG11', '{"field": "service", "reason": "archived"}'::jsonb, 'service is inactive');
  end if;
  if v_service.stock is not null and v_service.stock < p_quantity then
    perform public.refuse('DKG03', public.stock_short_facts(v_service.id, null, v_service.stock, p_quantity),
      format('out of stock: %s left', v_service.stock));
  end if;
  if p_quantity is null or p_quantity < 1 or p_quantity > 999 then
    perform public.refuse('DKG11', '{"field": "quantity", "reason": "out_of_range"}'::jsonb, 'quantity must be between 1 and 999');
  end if;
  v_unit := coalesce(public.negotiated_item_price(p_subject_member_id, 'services', v_service.id), v_service.price_cents);
  v_period := coalesce(p_period, to_char(v_day, 'YYYY-MM'));
  if v_period !~ '^\d{4}-\d{2}$' then
    perform public.refuse('DKG11', '{"field": "period", "reason": "not_a_month"}'::jsonb, 'period must be YYYY-MM');
  end if;

  if public.workspace_charges_vat(p_workspace_id) then
    select coalesce(
        public.vat_rate_percent_at(coalesce(v_service.vat_rate_id, public.item_rate_in_force(p_workspace_id, v_service.id, 'vat_rate_id')), v_day),
        public.workspace_default_vat_percent(p_workspace_id, v_day))
      into v_vat;
  else
    v_vat := 0;
  end if;

  -- the month whose bill will take it; the acceptance asks again
  v_bill := public.member_open_charge_period(p_subject_member_id, v_period);

  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (
    p_workspace_id, 'service_charge', 'submitted', v_actor.id, p_subject_member_id,
    jsonb_build_object(
      'service_id', v_service.id,
      'name', v_service.name,
      'price_cents', v_unit,
      'catalogue_price_cents', v_service.price_cents,
      'quantity', p_quantity,
      'amount_cents', v_unit * p_quantity,
      'vat_percent', v_vat,
      'period', v_bill,
      'day', v_day
    ) || case when v_bill <> v_period then jsonb_build_object('wanted_period', v_period) else '{}'::jsonb end,
    'pending'
  ) returning id into v_event_id;
  return v_event_id;
end;
$function$
