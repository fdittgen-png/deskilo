-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_address_json(a customer_addresses)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', a.id, 'subject_id', a.member_id, 'label', a.label, 'recipient', a.recipient, 'street', a.street,
    'postal_code', a.postal_code, 'city', a.city, 'subdivision', a.subdivision, 'country_code', a.country_code,
    'phone', a.phone, 'note', a.note, 'default_for_delivery', a.default_for_delivery,
    'archived', a.archived_at is not null, 'revision', a.revision);
$function$
