-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_detail_problem(p jsonb, p_scheme text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_iban text := upper(regexp_replace(coalesce(p->>'iban', ''), '[\s-]', '', 'g'));
  v_qr text := upper(regexp_replace(coalesce(p->>'qr_iban', ''), '[\s-]', '', 'g'));
  v_bic text := upper(regexp_replace(coalesce(p->>'bic', ''), '[\s-]', '', 'g'));
  v_code text := upper(regexp_replace(coalesce(p->>'bank_code', ''), '[\s-]', '', 'g'));
  v_lengths constant jsonb := '{"AD":24,"AT":20,"BE":16,"BG":22,"CH":21,"CY":28,"CZ":24,"DE":22,"DK":18,"EE":20,
    "ES":24,"FI":18,"FR":27,"GB":22,"GR":27,"HR":21,"HU":28,"IE":22,"IS":26,"IT":27,"LI":21,"LT":20,"LU":20,
    "LV":21,"MC":27,"MT":31,"NL":18,"NO":15,"PL":28,"PT":25,"RO":24,"SE":24,"SI":19,"SK":24,"SM":27}';
  v_check text;
  v_sum int := 0;
  i int;
begin
  foreach v_check in array array['iban', 'qr_iban'] loop
    if v_check = 'qr_iban' and p_scheme is distinct from 'ch' then continue; end if;
    declare
      v text := case v_check when 'iban' then v_iban else v_qr end;
      v_result text;
    begin
      if v = '' then continue; end if;
      v_result := public.supplier_iban_check(v);
      if v_result = 'format' or (v_lengths ? left(v, 2) and length(v) <> (v_lengths->>left(v, 2))::int) then
        return 'iban_shape';
      end if;
      if v_result = 'checksum' then return 'iban_check_digits'; end if;
      if v_check = 'qr_iban'
         and not (left(v, 2) in ('CH', 'LI') and substr(v, 5, 5) ~ '^[0-9]{5}$' and substr(v, 5, 5)::int between 30000 and 31999) then
        return 'qr_iban_range';
      end if;
    end;
  end loop;
  if v_bic <> '' and v_bic !~ '^[A-Z]{4}[A-Z]{2}[A-Z0-9]{2}([A-Z0-9]{3})?$' then return 'bic_shape'; end if;
  if v_code <> '' then
    if p_scheme = 'uk' and v_code !~ '^[0-9]{6}$' then return 'bank_code_shape'; end if;
    if p_scheme = 'ca' and v_code !~ '^[0-9]{8}$' then return 'bank_code_shape'; end if;
    if p_scheme = 'us' then
      if v_code !~ '^[0-9]{9}$' then return 'bank_code_shape'; end if;
      for i in 1 .. 9 loop
        v_sum := v_sum + (array[3, 7, 1, 3, 7, 1, 3, 7, 1])[i] * substr(v_code, i, 1)::int;
      end loop;
      if v_sum % 10 <> 0 then return 'bank_code_shape'; end if;
    end if;
  end if;
  if btrim(coalesce(p->>'paypal_me', '')) ~ '\s' then return 'paypal_space'; end if;
  return null;
end;
$function$
