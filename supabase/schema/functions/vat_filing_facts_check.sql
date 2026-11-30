-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_filing_facts_check(p_facts jsonb)
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_key text;
begin
  if p_facts is null or jsonb_typeof(p_facts) <> 'object' then
    raise exception 'the facts of a filing profile are an object' using errcode = 'DKV03', detail = 'facts_malformed';
  end if;
  for v_key in select jsonb_object_keys(p_facts) loop
    if v_key in ('monthly_refund', 'immediate_supply', 'cash_criterion_recipient') then
      if jsonb_typeof(p_facts -> v_key) <> 'boolean' then
        raise exception 'a filing flag is yes or no' using errcode = 'DKV03', detail = 'facts_malformed';
      end if;
    elsif v_key = 'declarant_fiscal_code' then
      if coalesce(p_facts ->> v_key, '') !~ '^([A-Z0-9]{16}|[0-9]{11})?$' then
        raise exception 'a declarant''s fiscal code has 16 letters and digits, or 11 digits' using errcode = 'DKV03', detail = 'facts_malformed';
      end if;
    elsif v_key = 'declarant_role' then
      if coalesce(p_facts ->> v_key, '') !~ '^([0-9]{1,2})?$' then
        raise exception 'the declarant role is its code' using errcode = 'DKV03', detail = 'facts_malformed';
      end if;
    else
      raise exception 'no VAT file states the fact %', v_key using errcode = 'DKV03', detail = 'facts_malformed';
    end if;
  end loop;
end;
$function$
