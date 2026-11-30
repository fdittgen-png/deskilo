-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_address_refusal(p_scheme text, p_id text, p_stored_scheme text, p_stored_id text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_scheme text := upper(btrim(coalesce(p_scheme, '')));
  v_id text := btrim(coalesce(p_id, ''));
  v_pattern text;
begin
  if v_id = '' then return null; end if;
  if v_scheme = upper(btrim(coalesce(p_stored_scheme, ''))) and v_id = btrim(coalesce(p_stored_id, '')) then
    return null;
  end if;
  v_pattern := public.einvoice_scheme_pattern(v_scheme);
  if v_pattern is null then return 'scheme'; end if;
  if v_id !~ ('^(?:' || v_pattern || ')$') then return 'identifier'; end if;
  return null;
end
$function$
