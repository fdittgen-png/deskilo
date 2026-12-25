-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_charges_declined_clean(p_header jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_sent jsonb := nullif(p_header -> 'charges_declined', 'null'::jsonb);
  v_ok boolean;
begin
  if v_sent is null then return p_header; end if;
  v_ok := jsonb_typeof(v_sent) = 'array';
  if v_ok then
    v_ok := jsonb_array_length(v_sent) <= 100
            and not exists (select 1 from jsonb_array_elements(v_sent) e
                             where jsonb_typeof(e) <> 'string' or char_length(btrim(e #>> '{}')) not between 1 and 20);
  end if;
  if not v_ok then
    raise exception 'the charges a document does without are a list of their codes' using errcode = 'DKQ06',
      detail = 'charges_declined';
  end if;
  return p_header || jsonb_build_object('charges_declined',
    (select jsonb_agg(distinct btrim(e)) from jsonb_array_elements_text(v_sent) e));
end;
$function$
