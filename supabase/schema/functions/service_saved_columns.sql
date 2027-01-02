-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.service_saved_columns()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['name', 'price_cents', 'active', 'vat_rate_id', 'supply_class',
               'description', 'duration_minutes', 'category_id', 'is_public',
               'offer_unit', 'offer_resource', 'offer_party_size', 'offer_eligibility', 'offer_fees_cents',
               'offered_as', 'usual_capacity', 'level', 'room_kind', 'delivery', 'session_join',
               'session_buffer_before_minutes', 'session_buffer_after_minutes', 'session_step_minutes', 'session_deposit_percent',
               'promo_price_cents', 'promo_from', 'promo_until', 'at_till'];
$function$
