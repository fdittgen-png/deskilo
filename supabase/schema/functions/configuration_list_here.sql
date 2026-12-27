-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_list_here(p_workspace_id uuid, p_spec jsonb, p_row jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row jsonb; v_missing text[] := '{}'; r record; v_k text; v_id uuid; v_keys jsonb; w public.workspaces; v_table text := p_spec->>'table';
begin
  select * into w from public.workspaces where id = p_workspace_id;
  -- only what the list names; a field nobody knows here is no difference
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into v_row from jsonb_each(p_row)
   where p_spec->'columns' ? key or p_spec->'refs' ? key or p_spec->'vat' ? key or key = 'place' and p_spec ? 'place';
  if p_spec ? 'money' and upper(coalesce(p_row->>'currency', '')) is distinct from upper(w.currency_code) then
    if exists (select 1 from jsonb_array_elements_text(p_spec->'money') m where v_row->>m is not null) then v_missing := v_missing || 'price'::text; end if;
    v_row := v_row - array(select jsonb_array_elements_text(p_spec->'money'));
    if v_table = 'charge_codes' and v_missing <> '{}' then v_row := v_row || '{"auto": "none", "active": false}'::jsonb; end if;
    -- a variant without its own price would be sold at the price of the goods
    if v_table = 'item_variants' and v_missing <> '{}' then v_row := v_row || '{"active": false}'::jsonb; end if;
  end if;
  if p_spec ? 'price' and v_row->>(p_spec->>'price') is null then
    v_row := v_row - (p_spec->>'price');
    if v_missing = '{}' then v_missing := v_missing || 'no_price'::text; end if;
  end if;
  if p_spec ? 'rates' and upper(coalesce(p_row->>'country', '')) is distinct from upper(w.country_code) then
    if exists (select 1 from jsonb_array_elements_text(p_spec->'rates') m where v_row->>m is not null) then v_missing := v_missing || 'rate'::text; end if;
    v_row := v_row - array(select jsonb_array_elements_text(p_spec->'rates'));
  end if;
  for v_k in select jsonb_object_keys(coalesce(p_spec->'vat', '{}'::jsonb)) loop
    if v_row->>v_k is not null and not exists (select 1 from public.vat_rates v where v.workspace_id = p_workspace_id and v.label = v_row->>v_k and v.active) then
      v_row := v_row - v_k; v_missing := v_missing || v_k;
      if v_table = 'charge_codes' then v_row := v_row || '{"vat_mode": "follow", "active": false}'::jsonb; end if;
    end if;
  end loop;
  for v_k in select jsonb_array_elements_text(coalesce(p_spec->'units', '[]'::jsonb)) loop
    if v_row->>v_k is not null and not exists (select 1 from public.workspace_units u where u.workspace_id = p_workspace_id and u.code = v_row->>v_k and not u.archived) then
      v_row := v_row - v_k; v_missing := v_missing || v_k;
    end if;
  end loop;
  for r in select key, value->>0 as target from jsonb_each(coalesce(p_spec->'refs', '{}'::jsonb)) where v_row ? key loop
    v_keys := '[]'::jsonb;
    for v_k in select j.v #>> '{}' from jsonb_path_query(v_row->r.key, 'strict $.**') j(v) where jsonb_typeof(j.v) = 'string' loop
      v_id := public.configuration_row_find(p_workspace_id, r.target, v_k);
      if v_id is null then v_missing := v_missing || r.key; else v_keys := v_keys || to_jsonb(public.configuration_row_key(r.target, p_workspace_id, v_id)); end if;
    end loop;
    if r.key = any (v_missing) then v_row := v_row - r.key;
    elsif jsonb_typeof(v_row->r.key) = 'array' then
      v_row := v_row || jsonb_build_object(r.key, coalesce((select jsonb_agg(distinct k order by k) from jsonb_array_elements_text(v_keys) k), '[]'::jsonb));
    elsif v_keys <> '[]'::jsonb then v_row := v_row || jsonb_build_object(r.key, v_keys->0); end if;
  end loop;
  if v_row->>'place' is not null and (select count(*) from public.configuration_places(p_workspace_id) p where p.path = v_row->>'place') <> 1 then
    v_row := v_row - 'place'; v_missing := v_missing || 'place'::text;
  end if;
  -- what a row cannot be without and does not say is missing as well
  if v_table = 'price_rule_lines' then
    if v_missing && array['product', 'place', 'class_room'] is not true and num_nonnulls(v_row->>'product', v_row->>'place', v_row->>'class_room') <> 1 then
      v_missing := v_missing || 'place'::text;
    end if;
    if v_row->>'price_minor' is null and not 'price' = any (v_missing) then v_missing := v_missing || 'price'::text; end if;
  else
    v_missing := v_missing || array(select m from jsonb_array_elements_text(coalesce(p_spec->'must', '[]'::jsonb)) m
      where m <> all (v_missing) and case when m = 'price' then v_row->>(p_spec->'money'->>0) is null else coalesce(v_row->m, 'null') in ('null', '[]') end);
  end if;
  if v_table = 'item_units' and not 'item' = any (v_missing) and (p_row->>'base' is distinct from (select s.inventory_unit from public.services s
         where s.workspace_id = p_workspace_id and s.id = public.configuration_row_find(p_workspace_id, 'services', v_row->>'item'))
       or exists (select 1 from public.workspace_units u where u.workspace_id = p_workspace_id and u.code = v_row->>'unit' and u.archived)) then
    v_missing := v_missing || 'unit'::text;
  end if;
  return jsonb_build_object('row', v_row, 'missing', to_jsonb(array(select distinct m from unnest(v_missing) m order by m)));
end;
$function$
