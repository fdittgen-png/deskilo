-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_service_charge_v1(p_workspace_id uuid, p_request_id uuid, p_subject_member_id uuid, p_service_id uuid, p_quantity integer, p_period text, p_expected_unit_cents integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_actor public.members;
  v_unit int;
  v_id uuid;
begin
  -- who may, before the request is looked up
  select * into v_actor from public.members
   where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_actor.id is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  if v_actor.id <> p_subject_member_id and not (v_actor.is_admin or v_actor.is_owner
       or public.has_permission(p_workspace_id, 'manageServices')) then
    raise exception 'only admins may add services for other members' using errcode = 'DKN01';
  end if;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'service_charge',
    md5(jsonb_build_array(auth.uid(), p_subject_member_id, p_service_id, p_quantity, p_period,
                          p_expected_unit_cents)::text));
  if v_done is not null then return v_done; end if;
  perform public.require_feature(p_workspace_id, 'services');
  if p_period is null or p_period !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    perform public.refuse('DKG11', '{"field": "period", "reason": "not_a_month"}'::jsonb, 'period must be a month YYYY-MM');
  end if;
  -- the unit price record_service_charge files, compared with the one shown
  select coalesce(public.negotiated_item_price(p_subject_member_id, 'services', s.id), s.price_cents) into v_unit
    from public.services s
   where s.id = p_service_id and s.workspace_id = p_workspace_id;
  if v_unit is not null and v_unit is distinct from p_expected_unit_cents then
    -- (raised here: refuse() takes the lettered DK codes only)
    raise exception 'the unit price is not the one shown' using errcode = 'DK409',
      detail = jsonb_build_object('field', 'price', 'unit_cents', v_unit)::text;
  end if;
  v_id := public.record_service_charge(p_workspace_id, p_subject_member_id, p_service_id, p_quantity, p_period);
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('id', v_id, 'unit_cents', v_unit, 'booked', public.settle_recorded_event(v_id)));
end;
$function$
