-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.posting_at_rate(p_entry jsonb, p_currency text, p_rate numeric, p_rate_date date, p_source text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_from text := p_entry ->> 'currency';
  v_scale numeric := power(10::numeric,
    public.currency_minor_digits(p_currency) - public.currency_minor_digits(v_from));
  v_lines jsonb := '[]'::jsonb;
  l jsonb;
  v_debit bigint;
  v_credit bigint;
  v_gap bigint := 0;
  v_side text;
  v_best int := -1;
  v_best_amount bigint := 0;
  v_i int;
begin
  for l in select e from jsonb_array_elements(coalesce(p_entry -> 'lines', '[]'::jsonb)) e loop
    if l ? 'blocked' then
      v_lines := v_lines || jsonb_build_array(l);
      continue;
    end if;
    v_debit := round((l ->> 'debit_cents')::bigint * p_rate * v_scale)::bigint;
    v_credit := round((l ->> 'credit_cents')::bigint * p_rate * v_scale)::bigint;
    v_gap := v_gap + v_debit - v_credit;
    v_lines := v_lines || jsonb_build_array(l || jsonb_build_object(
      'debit_cents', v_debit, 'credit_cents', v_credit,
      'original_cents', case when (l ->> 'debit_cents')::bigint <> 0
                             then (l ->> 'debit_cents')::bigint else (l ->> 'credit_cents')::bigint end));
  end loop;
  if v_gap <> 0 then
    -- Debits ahead: the largest credit takes the cents; credits ahead: the
    -- largest debit does.
    v_side := case when v_gap > 0 then 'credit_cents' else 'debit_cents' end;
    for v_i in 0 .. jsonb_array_length(v_lines) - 1 loop
      l := v_lines -> v_i;
      if l ? 'blocked' or (l ->> v_side)::bigint = 0 then continue; end if;
      if v_best < 0 or (l ->> v_side)::bigint > v_best_amount then
        v_best := v_i;
        v_best_amount := (l ->> v_side)::bigint;
      end if;
    end loop;
    if v_best >= 0 then
      v_lines := jsonb_set(v_lines, array[v_best::text, v_side], to_jsonb(v_best_amount + abs(v_gap)));
    end if;
  end if;
  return p_entry || jsonb_build_object(
    'currency', p_currency, 'original_currency', v_from,
    'exchange_rate', jsonb_build_object('rate', p_rate::text, 'rate_date', p_rate_date, 'source', p_source),
    'lines', v_lines);
end;
$function$
