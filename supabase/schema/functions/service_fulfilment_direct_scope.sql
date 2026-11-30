-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.service_fulfilment_direct_scope(p_workspace uuid, p_scope jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_subject uuid; v_item uuid; v_variant uuid;
  v_desc text; v_qty numeric; v_unit text;
begin
  if p_scope is null or jsonb_typeof(p_scope) <> 'object' then
    raise exception 'the scope of the engagement is missing' using errcode = 'DKF06', detail = 'scope';
  end if;
  begin v_subject := (p_scope ->> 'subject_id')::uuid; exception when others then v_subject := null; end;
  if v_subject is null or not public.billing_customer_ok(p_workspace, v_subject) then
    raise exception 'the customer is unknown' using errcode = 'DKF01', detail = 'subject';
  end if;
  v_desc := btrim(coalesce(p_scope ->> 'description', ''));
  if v_desc = '' or char_length(v_desc) > 200 then
    raise exception 'the description is needed' using errcode = 'DKF06', detail = 'description';
  end if;
  begin v_qty := (p_scope ->> 'quantity')::numeric; exception when others then v_qty := null; end;
  if v_qty is null or v_qty <= 0 or v_qty > 1000000 then
    raise exception 'the quantity is out of range' using errcode = 'DKF06', detail = 'quantity';
  end if;
  v_unit := btrim(coalesce(p_scope ->> 'unit', ''));
  if char_length(v_unit) > 40 then
    raise exception 'the unit is too long' using errcode = 'DKF06', detail = 'unit';
  end if;
  begin v_item := nullif(p_scope ->> 'item_id', '')::uuid; exception when others then
    raise exception 'unknown item' using errcode = 'DKF01', detail = 'item'; end;
  begin v_variant := nullif(p_scope ->> 'variant_id', '')::uuid; exception when others then
    raise exception 'unknown variant' using errcode = 'DKF01', detail = 'variant'; end;
  if v_item is not null and not exists (
       select 1 from public.services s where s.id = v_item and s.workspace_id = p_workspace) then
    raise exception 'unknown item' using errcode = 'DKF01', detail = 'item';
  end if;
  if not public.unit_is_pickable(p_workspace, v_unit, v_item) then
    raise exception 'the unit is not one of the business''s units' using errcode = 'DKF06', detail = 'unit';
  end if;
  if v_variant is not null and (v_item is null or not exists (
       select 1 from public.item_variants v
        where v.id = v_variant and v.item_id = v_item and v.workspace_id = p_workspace)) then
    raise exception 'unknown variant' using errcode = 'DKF01', detail = 'variant';
  end if;
  return jsonb_build_object('subject_id', v_subject, 'item_id', v_item, 'variant_id', v_variant,
    'scope', jsonb_build_object('description', v_desc, 'quantity', trim_scale(v_qty)::text, 'unit', v_unit,
      'item', (select s.name from public.services s where s.id = v_item),
      'variant', (select v.canonical from public.item_variants v where v.id = v_variant)));
end
$function$
