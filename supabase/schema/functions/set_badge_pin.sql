-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_badge_pin(p_pin text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_min int := (public.setting_value(null, 'security.badge_pin_min_length') #>> '{}')::int;
begin
  if auth.uid() is null then
    raise exception 'not signed in';
  end if;
  -- At least the registry's minimum (6 by default, #3091) and at most 8
  -- digits. A PIN set earlier keeps working until its owner changes it.
  if p_pin !~ ('^[0-9]{' || v_min || ',8}$') then
    -- the client pins this substring
    raise exception 'the PIN must be % to 8 digits', v_min;
  end if;
  if p_pin in ('0000','1111','2222','3333','4444','5555','6666','7777',
               '8888','9999','1234','12345','123456','1234567','12345678',
               '4321','0123','000000','111111','654321','121212','112233') then
    -- the client pins this substring
    raise exception 'that PIN is too easy to guess';
  end if;
  insert into public.account_badge_pins (user_id, pin_hash, pin_set_at, pin_length)
  values (auth.uid(), extensions.crypt(p_pin, extensions.gen_salt('bf', 10)), now(), length(p_pin))
  on conflict (user_id) do update
    set pin_hash = excluded.pin_hash, pin_set_at = excluded.pin_set_at,
        pin_length = excluded.pin_length;
end;
$function$
