-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.master_references_known()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_new jsonb := to_jsonb(new);
  v_old jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) end;
  v_i int := 0;
  v_col text;
  v_kind text;
  v_value text;
begin
  while v_i < tg_nargs loop
    v_col := tg_argv[v_i];
    v_kind := tg_argv[v_i + 1];
    v_i := v_i + 2;
    v_value := v_new ->> v_col;
    continue when v_value is null;
    continue when tg_op = 'UPDATE' and v_value is not distinct from v_old ->> v_col;
    continue when v_value = '' and right(v_kind, 1) = '?';
    if not public.master_reference_known(rtrim(v_kind, '?'), v_value) then
      -- a supplier article's price currency keeps the code its command gives (save_supplier_item_mapping_v1: DKG11)
      if tg_table_name = 'supplier_item_mappings' then
        perform public.stock_config_refuse(v_col, 'currency_unknown');
      end if;
      perform public.refuse('DKX08', jsonb_build_object('field', v_col, 'reason',
        case rtrim(v_kind, '?') when 'currency' then 'currency_unknown' when 'language' then 'language_unknown' else 'country_unknown' end),
        format('%s is not a value of its reference', v_col));
    end if;
  end loop;
  return new;
end;
$function$
