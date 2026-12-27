-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_first_amount_save(p_lease premises_leases, p_payload jsonb)
 RETURNS premises_leases
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  l public.premises_leases := p_lease;
  v_key text;
  v_value int;
begin
  foreach v_key in array array['first_amount_cents', 'first_every_months'] loop
    continue when not p_payload ? v_key;
    if l.status <> 'draft' then
      perform public.refuse('DKG11', jsonb_build_object('field', v_key, 'reason', 'not_draft'), 'a lease that runs has its amounts as terms');
    end if;
    if coalesce(p_payload ->> v_key, '') <> '' and not pg_input_is_valid(p_payload ->> v_key, 'integer') then
      perform public.refuse('DKG11', jsonb_build_object('field', v_key, 'reason', 'out_of_range'), 'the first amount is a whole number of cents, paid every 1, 3, 6 or 12 months');
    end if;
    v_value := nullif(p_payload ->> v_key, '')::int;
    if v_key = 'first_amount_cents' then
      if v_value <= 0 then
        perform public.refuse('DKG11', jsonb_build_object('field', v_key, 'reason', 'out_of_range'), 'the amount must be positive');
      end if;
      l.first_amount_cents := v_value;
    else
      if v_value not in (1, 3, 6, 12) then
        perform public.refuse('DKG11', jsonb_build_object('field', v_key, 'reason', 'out_of_range'), 'a term is paid every 1, 3, 6 or 12 months');
      end if;
      l.first_every_months := v_value;
    end if;
  end loop;
  if row(l.first_amount_cents, l.first_every_months) is distinct from row(p_lease.first_amount_cents, p_lease.first_every_months) then
    update public.premises_leases x set first_amount_cents = l.first_amount_cents, first_every_months = l.first_every_months
     where x.id = l.id returning x.* into l;
  end if;
  return l;
end;
$function$
