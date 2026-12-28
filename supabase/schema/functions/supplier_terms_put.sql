-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_terms_put(p_row suppliers, p_terms jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.suppliers := p_row;
  v_currency text;
  v_term int;
  v_lead int;
  v_profile uuid;
begin
  v_currency := case when p_terms ? 'order_currency' then nullif(upper(btrim(coalesce(p_terms ->> 'order_currency', ''))), '') else v_row.order_currency end;
  v_term := case when p_terms ? 'payment_term_days' then nullif(p_terms ->> 'payment_term_days', '')::int else v_row.payment_term_days end;
  v_lead := case when p_terms ? 'order_lead_days' then nullif(p_terms ->> 'order_lead_days', '')::int else v_row.order_lead_days end;
  v_profile := case when p_terms ? 'payment_term_profile_id' then nullif(p_terms ->> 'payment_term_profile_id', '')::uuid else v_row.payment_term_profile_id end;
  if v_profile is distinct from v_row.payment_term_profile_id and v_profile is not null and not exists (
       select 1 from public.payment_term_profiles p
        where p.id = v_profile and p.workspace_id = v_row.workspace_id and p.retired_at is null) then
    raise exception 'payment_term_profile_unknown' using errcode = 'DKX03', detail = 'profile_unknown';
  end if;
  if v_currency is not null and v_currency !~ '^[A-Z]{3}$' then
    raise exception 'a currency is three capital letters' using errcode = 'DKX02', detail = 'currency_invalid';
  end if;
  if v_term is not null and v_term not between 0 and 365 or v_lead is not null and v_lead not between 0 and 365 then
    raise exception 'a term is between 0 and 365 days' using errcode = 'DKX02', detail = 'term_invalid';
  end if;
  update public.suppliers set order_currency = v_currency, payment_term_days = v_term, order_lead_days = v_lead, payment_term_profile_id = v_profile where id = v_row.id;
  return jsonb_build_object('supplier_id', v_row.id, 'order_currency', v_currency, 'payment_term_days', v_term, 'order_lead_days', v_lead, 'payment_term_profile_id', v_profile);
end;
$function$
