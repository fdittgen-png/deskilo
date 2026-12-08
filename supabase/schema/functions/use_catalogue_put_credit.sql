-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_put_credit(p_credit_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.member_credits;
begin
  select * into c from public.member_credits where id = p_credit_id;
  if c.id is null then return null; end if;
  return public.use_catalogue_hold_credit(c,
    c.half_days - coalesce((select sum(u.half_days) from public.member_credit_uses u
                             where u.credit_id = c.id and u.released_at is null), 0)::int);
end
$function$
