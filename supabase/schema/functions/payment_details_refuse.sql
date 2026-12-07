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
  -- which field: an IBAN problem is the IBAN's when the IBAN alone has it, else the QR-IBAN's
  v_detail text := jsonb_build_object('field', case
    when v_problem in ('iban_shape', 'iban_check_digits')
      then case when public.payment_detail_problem(p - 'qr_iban', p_scheme) = v_problem then 'iban' else 'qr_iban' end
    when v_problem = 'qr_iban_range' then 'qr_iban'
    when v_problem = 'bic_shape' then 'bic'
    when v_problem = 'bank_code_shape' then 'bank_code'
    when v_problem = 'paypal_space' then 'paypal_me' end)::text;
begin
  if v_problem = 'iban_shape' then
    raise exception 'this is not an IBAN of its country''s shape' using errcode = 'DKP03', detail = v_detail;
  elsif v_problem = 'iban_check_digits' then
    raise exception 'the check digits of this IBAN do not match' using errcode = 'DKP04', detail = v_detail;
  elsif v_problem = 'bic_shape' then
    raise exception 'this is not a BIC' using errcode = 'DKP05', detail = v_detail;
  elsif v_problem = 'qr_iban_range' then
    raise exception 'this IBAN is not a QR-IBAN' using errcode = 'DKP06', detail = v_detail;
  elsif v_problem = 'bank_code_shape' then
    raise exception 'this is not a bank code of the country' using errcode = 'DKP07', detail = v_detail;
  elsif v_problem = 'paypal_space' then
    raise exception 'a PayPal handle has no spaces' using errcode = 'DKP08', detail = v_detail;
  end if;
end;
$function$
