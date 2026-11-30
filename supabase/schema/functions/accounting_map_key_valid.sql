-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_map_key_valid(p_kind text, p_key text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case p_kind
    when 'account' then p_key ~ '^[a-z_]{1,40}(:[A-Za-z0-9_.-]{1,60})?$'
    when 'item' then p_key ~ '^[a-z_]{1,40}(:[A-Za-z0-9_.-]{1,60})?$'
    when 'tax' then p_key ~ '^[A-Z][A-Z0-9_]{0,15}\|[A-Z]{2}(-[A-Z0-9]{1,3})?\|(taxed|zeroRated|exempt|outOfScope|reverseCharge)\|[0-9]{1,3}(\.[0-9]{1,4})?\|[A-Za-z0-9_.:-]{0,60}$'
    when 'party' then p_key ~ '^(member|site|supplier):[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    else false end;
$function$
