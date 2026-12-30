-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.fold_for_search(p_text text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE PARALLEL SAFE STRICT COST 5
 SET search_path TO ''
AS $function$
declare
  v_small text;
  v_folded text;
begin
  -- most texts hold plain letters only: there is nothing to fold
  if octet_length(p_text) = char_length(p_text) then return lower(p_text collate "C"); end if;
  v_small := translate(lower(p_text), 'ĦĲĿŦ', 'ħĳŀŧ');
  v_folded := translate(v_small,
    'àáâãäåāăąÀÁÂÃÄÅĀĂĄ' || 'çćĉċčÇĆĈĊČ' || 'ðďđÐĎĐ' || 'èéêëēĕėęěÈÉÊËĒĔĖĘĚ' || 'ĝğġģĜĞĠĢ' || 'ĥĤ' || 'ìíîïĩīĭįıÌÍÎÏĨĪĬĮİ'
      || 'ĵĴ' || 'ķĶ' || 'ĺļľłĹĻĽŁ' || 'ñńņňŉŋÑŃŅŇŊ' || 'òóôõöøōŏőÒÓÔÕÖØŌŎŐ' || 'ŕŗřŔŖŘ' || 'śŝşšŚŜŞŠ' || 'ţťŢŤ'
      || 'ùúûüũūŭůűųÙÚÛÜŨŪŬŮŰŲ' || 'ŵŴ' || 'ýÿŷÝŸŶ' || 'źżžŹŻŽ',
    repeat('a', 18) || repeat('c', 10) || repeat('d', 6) || repeat('e', 18) || repeat('g', 8) || repeat('h', 2) || repeat('i', 18)
      || repeat('j', 2) || repeat('k', 2) || repeat('l', 8) || repeat('n', 11) || repeat('o', 18) || repeat('r', 6)
      || repeat('s', 8) || repeat('t', 4) || repeat('u', 20) || repeat('w', 2) || repeat('y', 6) || repeat('z', 6));
  v_folded := replace(replace(v_folded, 'ß', 'ss'), 'ẞ', 'ss');
  v_folded := replace(replace(v_folded, 'æ', 'ae'), 'Æ', 'ae');
  v_folded := replace(replace(v_folded, 'œ', 'oe'), 'Œ', 'oe');
  v_folded := replace(replace(v_folded, 'þ', 'th'), 'Þ', 'th');
  -- an accent mark that stands apart from its letter, as some computers and files write é
  v_folded := regexp_replace(v_folded, '[\u0300-\u036F]', '', 'g');
  -- accent marks alone stay: an empty search would find everything
  return coalesce(nullif(v_folded, ''), v_small);
end;
$function$
