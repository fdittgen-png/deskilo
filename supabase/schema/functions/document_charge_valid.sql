-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_charge_valid(p_charge jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when jsonb_typeof(p_charge) is distinct from 'object' then false
    else p_charge - 'code' - 'auto' - 'group' - 'with' = '{}'::jsonb
     and coalesce(p_charge ->> 'with', 'goods') in ('goods', 'service')
     and jsonb_typeof(p_charge -> 'code') is not distinct from 'string'
     and char_length(btrim(p_charge ->> 'code')) between 1 and 20
     and coalesce(jsonb_typeof(p_charge -> 'auto'), 'null') in ('null', 'boolean')
     and coalesce(p_charge ->> 'group' ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$', true) end;
$function$
