-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_numbers_return(p_stays uuid, p_goes uuid, p_taken jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_held jsonb := public.record_join_details(p_goes, false);
  v_key text;
  v_into text;
begin
  for v_key, v_into in select key, value from jsonb_each_text(p_taken) where v_held ->> key <> '' loop
    if v_into = 'party' then
      update public.billing_parties b
         set vat_id = case v_key when 'vat_id' then '' else b.vat_id end, legal_id = case v_key when 'legal_id' then '' else b.legal_id end,
             revision = b.revision + 1
       where b.member_id = p_stays and btrim(to_jsonb(b) ->> v_key) = v_held ->> v_key;
    else
      update public.managed_identities i set identity = i.identity - v_key
       where i.member_id = p_stays and btrim(i.identity ->> v_key) = v_held ->> v_key;
    end if;
  end loop;
end;
$function$
