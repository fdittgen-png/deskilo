-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.delivery_terms()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select '{"EXW": ["customer"], "FCA": ["carrier_customer"], "FAS": ["carrier_customer"], "FOB": ["carrier_customer"],
           "CPT": ["business", "carrier_business"], "CIP": ["business", "carrier_business"], "DAP": ["business", "carrier_business"],
           "DPU": ["business", "carrier_business"], "DDP": ["business", "carrier_business"], "CFR": ["business", "carrier_business"],
           "CIF": ["business", "carrier_business"]}'::jsonb;
$function$
