-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_refusal(p_code text, p_message text, p_detail text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_detail jsonb;
begin
  begin
    v_detail := nullif(p_detail, '')::jsonb;
  exception when invalid_text_representation then v_detail := null;
  end;
  return jsonb_strip_nulls(jsonb_build_object('code', p_code, 'message', p_message,
    'field', v_detail ->> 'field', 'reason', v_detail ->> 'reason'));
end;
$function$
