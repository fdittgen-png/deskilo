-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_numbers_return(p_stays uuid, p_taken jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_key text;
  v_one jsonb;
begin
  for v_key, v_one in select key, value from jsonb_each(p_taken) loop
    if v_one ->> 'into' = 'party' then
      update public.billing_parties b
         set vat_id = case v_key when 'vat_id' then '' else b.vat_id end, legal_id = case v_key when 'legal_id' then '' else b.legal_id end,
             revision = b.revision + 1
       where b.member_id = p_stays and md5(to_jsonb(b) ->> v_key) = v_one ->> 'after';
    else
      update public.managed_identities i set identity = i.identity - v_key
       where i.member_id = p_stays and md5(i.identity ->> v_key) = v_one ->> 'after';
    end if;
  end loop;
end;
$function$
