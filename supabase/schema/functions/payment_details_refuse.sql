-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_details_refuse(p jsonb, p_scheme text)
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_problem text := public.payment_detail_problem(p, p_scheme);
begin
  if v_problem = 'iban_shape' then
    raise exception 'this is not an IBAN of its country''s shape' using errcode = 'DKP03';
  elsif v_problem = 'iban_check_digits' then
    raise exception 'the check digits of this IBAN do not match' using errcode = 'DKP04';
  elsif v_problem = 'bic_shape' then
    raise exception 'this is not a BIC' using errcode = 'DKP05';
  elsif v_problem = 'qr_iban_range' then
    raise exception 'this IBAN is not a QR-IBAN' using errcode = 'DKP06';
  elsif v_problem = 'bank_code_shape' then
    raise exception 'this is not a bank code of the country' using errcode = 'DKP07';
  elsif v_problem = 'paypal_space' then
    raise exception 'a PayPal handle has no spaces' using errcode = 'DKP08';
  end if;
end;
$function$
