-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_worth_changed(t session_fee_statements)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('line_id', l.id, 'session_id', l.session_id, 'practitioner_id', l.practitioner_id,
           'practitioner_name', (select p.display_name from public.session_practitioners p where p.id = l.practitioner_id),
           'service_id', l.service_id, 'service_name', (select s.name from public.services s where s.id = l.service_id),
           'day', l.day, 'starts_at', l.starts_at, 'period_start', c.period_start, 'share_points', l.share_points,
           'worth_then', k.worth, 'worth_now', n.worth, 'fee_paid', k.paid, 'fee_now', public.session_fee_share(n.worth, l.share_points))
           order by l.starts_at, l.id), '[]'::jsonb)
    from public.session_fee_statements c
    join public.session_fee_lines l on l.statement_id = c.id and l.kind = 'session' and l.basis = 'share'
    cross join lateral (
      select l.fee_minor + coalesce(sum(f.fee_minor), 0)::bigint as paid,
             coalesce((array_agg(f.worth_minor order by x.state = 'proposed' desc, x.confirmed_at desc, x.period_start desc)
                         filter (where f.worth_minor is not null))[1], l.worth_minor) as worth,
             bool_or(x.id = t.id) as here, bool_or(x.state = 'proposed') as taken
        from public.session_fee_lines f join public.session_fee_statements x on x.id = f.statement_id
       where f.corrects_line_id = l.id) k
    cross join lateral (select public.session_fee_worth(l.session_id, t.currency) as worth offset 0) n
   where t.state = 'proposed' and c.state = 'confirmed' and c.workspace_id = t.workspace_id and c.supplier_id = t.supplier_id
     and c.currency = t.currency
     and case when k.taken then k.here
              else t.id = (select x.id from public.session_fee_statements x
                            where x.workspace_id = t.workspace_id and x.supplier_id = t.supplier_id and x.state = 'proposed'
                              and x.period_start > c.period_start order by x.period_start limit 1) end
     and n.worth <> k.worth and public.session_fee_share(n.worth, l.share_points) <> k.paid;
$function$
