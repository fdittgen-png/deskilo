-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_local_slot_catalogue()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select $json$[
    {"slot":"legal_identity","feature":"invoicing","required":true,"route":"/legal-identity",
     "fields":["workspace.legal_id","workspace.street","workspace.postal_code","workspace.city"]},
    {"slot":"payment_details","feature":"invoicing","required":false,"route":"/payment-methods",
     "fields":["workspace.payment_instructions.iban","workspace.payment_instructions.reference"]},
    {"slot":"payment_provider","feature":"onlinePayments","required":true,"route":"/payment-config",
     "fields":[]},
    {"slot":"einvoice_platform","feature":"einvoiceCustomerDelivery","required":true,"route":"/einvoice-config",
     "fields":[]},
    {"slot":"site","feature":"multiSite","required":true,"route":"/settings/sites",
     "fields":["tables.sites[].name","tables.sites[].street","tables.sites[].city"]}
  ]$json$::jsonb;
$function$
