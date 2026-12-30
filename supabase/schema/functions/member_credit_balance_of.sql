-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_credit_balance_of(p_member_id uuid, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(c.half_days - coalesce((
           select sum(u.half_days) from public.member_credit_uses u
            where u.credit_id = c.id and u.released_at is null), 0)), 0)::int
    from public.member_credits c
   where c.member_id = p_member_id
     and (c.expires_at is null or c.expires_at > coalesce(p_at, public.business_now(c.workspace_id)));
$function$
