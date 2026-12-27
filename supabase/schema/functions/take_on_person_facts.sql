-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_person_facts(p_kind text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_kind
    when 'customers' then jsonb_build_object('first_name', p_data ->> 'first_name', 'last_name', p_data ->> 'last_name',
      'company', p_data ->> 'company', 'vat_id', p_data ->> 'vat_id', 'legal_id', p_data ->> 'legal_id', 'email', p_data ->> 'email',
      'phone', p_data ->> 'phone', 'postal_code', p_data ->> 'postal_code', 'country_code', p_data ->> 'country_code')
    -- the contact of a supplier is a free text: an address or a number in it is read as the form reads it
    when 'suppliers' then jsonb_build_object('name', p_data ->> 'name', 'vat_id', p_data ->> 'vat_id',
      'email', case when p_data ->> 'contact' like '%@%' then p_data ->> 'contact' end,
      'phone', case when p_data ->> 'contact' not like '%@%' and p_data ->> 'contact' ~ '[0-9]' then p_data ->> 'contact' end,
      'postal_code', p_data ->> 'postal_code', 'country_code', p_data ->> 'country_code') end;
$function$
