-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_code_check(p_workspace_id uuid, p_item_id uuid, p_field text, p_code jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_code text := btrim(coalesce(p_code ->> 'code', ''));
  v_kind text := coalesce(p_code ->> 'kind', '');
begin
  if v_kind not in ('gtin', 'own') then
    perform public.stock_config_refuse(p_field || '.kind', 'kind_unknown');
  end if;
  if v_code !~ '^[0-9A-Za-z._/-]{1,64}$' then
    perform public.stock_config_refuse(p_field || '.code', 'code_malformed');
  end if;
  if v_kind = 'gtin' then
    if v_code !~ '^[0-9]+$' or char_length(v_code) not in (8, 12, 13, 14) then
      perform public.stock_config_refuse(p_field || '.code', 'gtin_length');
    end if;
    if not public.stock_gtin_valid(v_code) then
      perform public.stock_config_refuse(p_field || '.code', 'gtin_check');
    end if;
  end if;
  perform public.refuse('DKG11', jsonb_build_object('field', p_field || '.code', 'reason', 'code_duplicate',
                                                    'item_id', s.id, 'item_name', s.name), 'another item has this code')
     from public.item_codes c join public.services s on s.id = c.item_id
    where c.workspace_id = p_workspace_id and c.code = v_code and c.item_id <> p_item_id;
  return v_code;
end;
$function$
