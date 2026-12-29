-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_book_receipts(p_workspace_id uuid, p_tz text)
 RETURNS TABLE(id uuid, kind text, number text, currency text, finalized_at timestamp with time zone, day date, total_minor bigint, sale_id uuid, session_id uuid, till_name text, site_id uuid, close_id uuid, final_at timestamp with time zone, left_out boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select r.id, r.kind, r.number, r.currency, r.finalized_at, d.day, r.total_minor, coalesce(o.id, r.id), s.id, t.name, t.site_id, c.id,
         case when f.at is not null then greatest(f.at, r.finalized_at) end,
         f.at is null or public.till_day_left_out(p_workspace_id, d.day)
    from public.counter_receipts r
    left join public.counter_receipts o on o.workspace_id = r.workspace_id and o.id = r.corrects_receipt_id
    left join public.counter_till_sessions s on s.workspace_id = r.workspace_id and s.id = coalesce(r.till_session_id, o.till_session_id)
    left join public.counter_tills t on t.workspace_id = r.workspace_id and t.id = s.till_id
    left join public.counter_day_closes c on c.workspace_id = r.workspace_id and c.id = s.day_close_id
    cross join lateral (select (r.finalized_at at time zone p_tz)::date as day,
                               ((coalesce(o.finalized_at, r.finalized_at) at time zone p_tz)::date + 1)::timestamp at time zone p_tz as over) d
    cross join lateral (select case when s.id is not null then c.created_datetime when d.over <= now() then d.over end as at) f
   where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind in ('sale', 'correction');
$function$
