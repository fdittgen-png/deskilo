-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_einvoice_address()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_refusal text;
begin
  v_refusal := public.einvoice_address_refusal(
    new.invoice_legal ->> 'einvoice_endpoint_scheme', new.invoice_legal ->> 'einvoice_endpoint_id',
    case when tg_op = 'UPDATE' then old.invoice_legal ->> 'einvoice_endpoint_scheme' end,
    case when tg_op = 'UPDATE' then old.invoice_legal ->> 'einvoice_endpoint_id' end);
  if v_refusal is not null then
    perform public.refuse('DKL02', jsonb_build_object('reason', v_refusal),
      'the e-invoicing address is not of a scheme of the list');
  end if;
  return new;
end
$function$
