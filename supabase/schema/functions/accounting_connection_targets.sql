-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_connection_targets()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select '{
    "bexio_api": ["oauth2", "token"],
    "business_central_ca": ["token"],
    "business_central_ch": ["token"],
    "business_central_de": ["token"],
    "business_central_fr": ["token"],
    "business_central_gb": ["token"],
    "business_central_us": ["token"],
    "hmrc_mtd": ["oauth2"],
    "pennylane_api": ["oauth2", "token"],
    "quickbooks_online_ca": ["oauth2"],
    "quickbooks_online_gb": ["oauth2"],
    "quickbooks_online_us": ["oauth2"],
    "sage_business_cloud_ca": ["oauth2"],
    "sage_business_cloud_de": ["oauth2"],
    "sage_business_cloud_es": ["oauth2"],
    "sage_business_cloud_fr": ["oauth2"],
    "sage_business_cloud_gb": ["oauth2"],
    "sage_business_cloud_ie": ["oauth2"],
    "sage_business_cloud_us": ["oauth2"],
    "xero_ca": ["oauth2"],
    "xero_eu": ["oauth2"],
    "xero_gb": ["oauth2"],
    "xero_us": ["oauth2"]
  }'::jsonb
$function$
