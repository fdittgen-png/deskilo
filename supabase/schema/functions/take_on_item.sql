-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_item(p_workspace uuid, p_text text, OUT item_id uuid, OUT variant_id uuid)
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_text text := btrim(coalesce(p_text, ''));
  v_found jsonb;
begin
  select r.record_id into item_id
    from public.take_on_rows r join public.take_on_batches b on b.id = r.batch_id
   where r.workspace_id = p_workspace and r.key = v_text and r.verdict = 'accepted' and r.record_id is not null
     and b.kind = 'items'
   order by r.applied_at desc nulls last, r.id limit 1;
  if item_id is not null then return; end if;
  select c.item_id, c.variant_id into item_id, variant_id
    from public.item_codes c where c.workspace_id = p_workspace and c.code = v_text
     and c.item_id not in (select public.take_on_withdrawn(p_workspace, 'items', array[c.item_id]));
  if item_id is not null then return; end if;
  -- a barcode in another length of the same number is found as a scanner finds it
  v_found := public.stock_resolve_code_v1(p_workspace, v_text);
  if v_found ->> 'matched_by' in ('own_code', 'gtin', 'unit_code')
     and not exists (select public.take_on_withdrawn(p_workspace, 'items', array[(v_found #>> '{item,id}')::uuid])) then
    item_id := (v_found #>> '{item,id}')::uuid;
    variant_id := (v_found #>> '{variant,id}')::uuid;
  else
    perform public.refuse('DKG11', '{"field": "item", "reason": "unknown"}'::jsonb,
      'no item was brought with this key, and none has this barcode');
  end if;
end;
$function$
