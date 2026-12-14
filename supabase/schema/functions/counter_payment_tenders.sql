-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_payment_tenders(p_tenders jsonb, p_amount bigint)
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_t jsonb;
  v_sum bigint := 0;
begin
  if coalesce(jsonb_typeof(p_tenders), '') <> 'array' or jsonb_array_length(p_tenders) = 0 then
    raise exception 'a payment is settled by its tenders' using errcode = 'DKL06', detail = 'tenders_missing';
  end if;
  for v_t in select value from jsonb_array_elements(p_tenders) loop
    if coalesce(v_t ->> 'kind', '') not in ('cash', 'other') then
      raise exception 'this tender is not taken here' using errcode = 'DKL06', detail = 'tender_kind';
    end if;
    if coalesce(v_t ->> 'amount_minor', '') !~ '^[0-9]{1,12}$' or (v_t ->> 'amount_minor')::bigint <= 0 then
      raise exception 'this tender has no amount' using errcode = 'DKL06', detail = 'tender_amount';
    end if;
    if v_t ? 'cash_given_minor' and (v_t ->> 'kind' <> 'cash' or coalesce(v_t ->> 'cash_given_minor', '') !~ '^[0-9]{1,12}$'
        or (v_t ->> 'cash_given_minor')::bigint < (v_t ->> 'amount_minor')::bigint) then
      raise exception 'the cash given does not cover this tender' using errcode = 'DKL06', detail = 'cash_given';
    end if;
    v_sum := v_sum + (v_t ->> 'amount_minor')::bigint;
  end loop;
  if v_sum <> p_amount then
    raise exception 'the tenders do not add up to the amount' using errcode = 'DKL06', detail = 'tender_sum';
  end if;
end
$function$
