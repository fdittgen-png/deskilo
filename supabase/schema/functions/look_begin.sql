-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.look_begin(p_look text, p_method text, p_path text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_claims jsonb := coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb;
  v jsonb := '{"no": "signed_in", "status": 403}';
begin
  -- a signed-in person, an assistant and the server itself never look around with somebody else's eyes
  if v_claims ->> 'sub' is null and coalesce(v_claims ->> 'role', 'anon') = 'anon' and not v_claims ? 'client_id' then
    perform set_config('role', 'authenticated', true);
    v := public.look_answer(p_look, p_method, p_path);
  end if;
  if v ? 'no' then
    raise sqlstate 'PGRST' using
      message = json_build_object('code', 'DKR38', 'message', 'a visitor of the examples may not do this: ' || (v ->> 'no'),
                                  'details', json_build_object('reason', v ->> 'no')::text)::text,
      detail = json_build_object('status', (v ->> 'status')::integer, 'headers',
                                 case when v ? 'wait' then json_build_object('Retry-After', v ->> 'wait') else json_build_object() end)::text;
  end if;
  perform set_config('request.jwt.claims', (v -> 'claims')::text, true);
  perform set_config('statement_timeout', '5s', true);
  if not (v ->> 'writes')::boolean then
    perform set_config('transaction_read_only', 'on', true);
  end if;
end
$function$
