-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_delivery_xml(p_delivery einvoice_deliveries)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare
  v_bytes bytea := p_delivery.source_bytes;
  v_named text;
begin
  if p_delivery.file_type = 'pdf' then return p_delivery.source_xml; end if;
  if substring(v_bytes from 1 for 3) = '\xefbbbf'::bytea then
    return convert_from(substring(v_bytes from 4), 'UTF8');
  end if;
  v_named := lower(substring(encode(substring(v_bytes from 1 for 200), 'escape')
                             from '^<\?xml[^>]*?\sencoding\s*=\s*["'']([A-Za-z0-9._:-]+)["'']'));
  if v_named is null or v_named in ('utf-8', 'utf8', 'us-ascii') then return convert_from(v_bytes, 'UTF8'); end if;
  if v_named <> 'iso-8859-1' then return null; end if;
  -- each byte is the letter of its number; the copy keeps the file from being unpacked again for every byte
  v_bytes := substring(v_bytes from 1);
  return (select string_agg(chr(get_byte(v_bytes, n)), '' order by n) from generate_series(0, octet_length(v_bytes) - 1) n);
exception when character_not_in_repertoire or untranslatable_character or program_limit_exceeded then
  -- bytes that are no letters of the encoding, or a zero byte
  return null;
end;
$function$
