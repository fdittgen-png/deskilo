-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_address_choice_valid(p_choice jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case coalesce(jsonb_typeof(p_choice), 'null')
    when 'null' then true
    when 'object' then
      p_choice - array['source', 'address_id', 'label', 'recipient', 'street', 'postal_code', 'city', 'subdivision',
                       'country_code', 'phone', 'note'] = '{}'::jsonb
      and case p_choice ->> 'source'
            when 'customer' then p_choice ->> 'address_id' is null
            when 'saved' then coalesce(p_choice ->> 'address_id'
              ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$', false)
            else false end
    else false end;
$function$
