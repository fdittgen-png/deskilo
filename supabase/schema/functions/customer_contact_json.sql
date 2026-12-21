-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_contact_json(c customer_contacts)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', c.id, 'subject_id', c.member_id, 'name', c.name, 'function', c.function,
                            'email', c.email, 'phone', c.phone, 'note', c.note, 'preferred', c.preferred,
                            'retired', c.retired_at is not null, 'revision', c.revision);
$function$
