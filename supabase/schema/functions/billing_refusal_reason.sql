-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_refusal_reason(p_sqlstate text, p_detail text, OUT code text, OUT detail text)
 RETURNS record
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_missing text[] := string_to_array(coalesce(p_detail, ''), ',');
begin
  if p_sqlstate = 'DKI01' then
    detail := left(coalesce(p_detail, ''), 500);
    code := case
      when 'approval_required' = any (v_missing) then 'approval_required'
      when 'invoice_feature_disabled' = any (v_missing) then 'issuing_closed'
      when exists (select 1 from unnest(v_missing) m where m like 'seller\_%') then 'business_details_missing'
      when exists (select 1 from unnest(v_missing) m where m like 'buyer\_%') then 'customer_details_missing'
      when 'vies_unverified' = any (v_missing) then 'vat_number_unverified'
      else 'invoice_details_missing' end;
  else
    code := case when p_sqlstate like 'DK%' then 'refused' else 'server_fault' end;
    detail := p_sqlstate;
  end if;
end;
$function$
