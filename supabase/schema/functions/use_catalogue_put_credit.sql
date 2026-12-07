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
  v_tz text;
begin
  select * into c from public.member_credits where id = p_credit_id;
  if c.id is null then return null; end if;
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = c.workspace_id;
  return public.use_catalogue_put_holding(c.workspace_id, c.member_id, public.use_catalogue_credit_product(c),
    jsonb_build_object('table', 'member_credits', 'id', c.id::text),
    c.half_days - coalesce((select sum(u.half_days) from public.member_credit_uses u
                             where u.credit_id = c.id and u.released_at is null), 0)::int,
    (c.purchased_at at time zone v_tz)::date,
    case when c.expires_at is null then null
         else greatest(((c.expires_at - interval '1 microsecond') at time zone v_tz)::date, (c.purchased_at at time zone v_tz)::date) end);
end
$function$
