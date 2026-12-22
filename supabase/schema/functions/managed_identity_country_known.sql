-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.managed_identity_country_known()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_code text := btrim(coalesce(new.identity ->> 'country_code', ''));
  v_stored text;
begin
  if v_code = '' then
    return new;
  end if;
  -- update_managed_identity saves by insert ... on conflict, so an insert compares with the row it would replace
  v_stored := case when tg_op = 'UPDATE' then old.identity ->> 'country_code'
                   else (select mi.identity ->> 'country_code' from public.managed_identities mi
                          where mi.member_id = new.member_id) end;
  if new.identity ->> 'country_code' is not distinct from v_stored then
    return new;
  end if;
  -- the identity clean-up trims but keeps the case, so a code typed `fr` is the list's FR
  if not public.country_known(upper(v_code), 'postal') then
    perform public.refuse('DKX08', jsonb_build_object('field', 'country_code', 'reason', 'country_unknown'),
      '1260: country_code is not a value of its reference');
  end if;
  return new;
end;
$function$
