-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_supplier_v2(p_workspace_id uuid, p_supplier_id uuid, p_request_id uuid, p_seen jsonb, p_changes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_columns constant text[] := array['name', 'tax_id_entered', 'tax_id_kind', 'street', 'postal_code', 'city', 'country_code', 'subdivision',
                                     'contact', 'supplier_number'];
  v_groups constant jsonb := '{"tax_id_kind": "tax_id_entered", "subdivision": "country_code"}'::jsonb;
  v_digest text;
  v_done jsonb;
  v_row public.suppliers;
  v_held jsonb := '{}'::jsonb;
  v_will jsonb;
  v_put jsonb;
  v_id uuid;
begin
  perform public.supplier_guard(p_workspace_id);
  perform public.seen_changes_check(p_seen, p_changes, v_columns, v_groups, p_supplier_id is null);
  v_digest := md5(coalesce(p_supplier_id::text, '') || '|' || p_seen::text || '|' || p_changes::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'supplier_save', v_digest);
  if v_done is not null then
    return v_done;
  end if;
  if p_supplier_id is not null then
    select * into v_row from public.suppliers s where s.id = p_supplier_id and s.workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'unknown supplier' using errcode = 'DKX02', detail = 'supplier_unknown';
    end if;
    v_held := to_jsonb(v_row);
  end if;
  v_will := public.supplier_compared(v_held || p_changes);
  if v_row.id is not null then
    if v_will ->> 'supplier_number' = '' then
      -- a number that was emptied is not taken away: the supplier keeps the one it has
      v_will := v_will || jsonb_build_object('supplier_number', v_held -> 'supplier_number');
    end if;
    perform public.moved_values_refuse(p_workspace_id, v_columns, v_groups, v_held, public.supplier_compared(v_held || p_seen), v_will,
                                       public.supplier_compared(v_held), '{}'::jsonb);
  end if;
  -- what was not changed is written back as it stands, and the tax number as it was typed
  select v_held || jsonb_object_agg(k, case when k = 'tax_id_entered' then p_changes -> k else v_will -> k end) into v_put
    from jsonb_object_keys(p_changes) k;
  v_id := public.save_supplier(p_workspace_id, p_supplier_id, v_put ->> 'name', v_put ->> 'tax_id_entered', v_put ->> 'tax_id_kind',
                               v_put ->> 'street', v_put ->> 'postal_code', v_put ->> 'city', v_put ->> 'country_code', v_put ->> 'contact',
                               v_put ->> 'supplier_number', v_put ->> 'subdivision');
  select jsonb_object_agg(e.key, e.value) into v_put
    from public.suppliers s, jsonb_each(to_jsonb(s)) e
   where s.id = v_id and e.key = any (array['id', 'workspace_id', 'tax_identifier', 'status'] || v_columns);
  return public.request_finish(p_workspace_id, p_request_id, 'supplier_save', v_digest, v_put);
end;
$function$
