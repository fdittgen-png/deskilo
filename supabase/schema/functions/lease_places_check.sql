-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_places_check(p_lease premises_leases, p_from date DEFAULT NULL::date)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c record;
begin
  with floors as materialized (
    select * from public.floor_site_spans(p_lease.workspace_id)
  ), covered as (
    -- one row for each stretch of days a place spends at one site; a site itself has no floor and stays one row
    select p.id, p.lease_id, p.kind, p.place_id, greatest(p.covered_from, f.from_day) as covered_from,
           least(p.covered_to, l.effective_end, nullif(f.until_day, 'infinity') - 1) as covered_end,
           case when f.site_id is null then coalesce(x.ids, array[p.place_id])
                else f.site_id || x.ids[array_position(x.ids, f.floor_id):] end as ids,
           case when f.site_id is null then x.names else f.name || x.names[array_position(x.ids, f.floor_id):] end as names,
           x.spot, l.premises, l.supplier_id
      from public.premises_leases l
      join public.lease_places p on p.lease_id = l.id
      cross join lateral public.lease_place_spot(p.workspace_id, p.kind, p.place_id) x
      left join floors f on f.floor_id = any(x.ids)
     where l.workspace_id = p_lease.workspace_id
       and (l.id = p_lease.id or l.status in ('active', 'notice_given') or (l.status = 'ended' and l.effective_end >= p_from))
       -- a place from after the day its lease ends is never covered
       and p.covered_from <= coalesce(least(p.covered_to, l.effective_end), 'infinity')
       and greatest(p.covered_from, f.from_day)
           <= coalesce(least(p.covered_to, l.effective_end, nullif(f.until_day, 'infinity') - 1), 'infinity')
  )
  select a.lease_id = b.lease_id as own, a.place_id = b.place_id as same, b.place_id = any(a.ids) as inside,
         coalesce(nullif(a.names[cardinality(a.names)], ''), a.kind) as place_name,
         coalesce(nullif(b.names[cardinality(b.names)], ''), b.kind) as other_name,
         jsonb_build_object('kind', a.kind, 'id', a.place_id, 'name', a.names[cardinality(a.names)], 'path', coalesce(to_jsonb(a.names), '[]')) as place,
         jsonb_build_object('kind', b.kind, 'id', b.place_id, 'name', b.names[cardinality(b.names)], 'path', coalesce(to_jsonb(b.names), '[]')) as other,
         b.lease_id, b.premises, s.name as supplier_name,
         greatest(a.covered_from, b.covered_from) as both_from, least(a.covered_end, b.covered_end) as both_to
    into c
    from covered a
    join covered b on b.id <> a.id and a.covered_from <= coalesce(b.covered_end, 'infinity') and b.covered_from <= coalesce(a.covered_end, 'infinity')
     and (p_from is null or coalesce(least(a.covered_end, b.covered_end), 'infinity') >= p_from)
     -- within the lease the inner place is named first; the place of another lease may be on either side
     and (b.place_id = any(a.ids) or (b.lease_id <> a.lease_id and a.place_id = any(b.ids)))
    left join public.suppliers s on s.id = b.supplier_id
   where a.lease_id = p_lease.id
   order by a.lease_id <> b.lease_id, a.spot collate "C", b.spot collate "C", a.covered_from, b.covered_from
   limit 1;
  if not found then return; end if;

  if c.own then
    perform public.refuse('DKG11', jsonb_build_object('field', 'places', 'reason', case when c.same then 'twice' else 'part_of' end,
        'place', c.place, 'other', c.other),
      case when c.same then format('%s is named twice for the same time', c.place_name) else format('%s is part of %s', c.place_name, c.other_name) end);
  end if;
  perform public.refuse('DKG11', jsonb_build_object('field', 'places', 'reason', 'covered', 'place', c.place, 'other', c.other,
      'lease', jsonb_build_object('id', c.lease_id, 'premises', c.premises, 'supplier_name', c.supplier_name), 'from', c.both_from, 'to', c.both_to),
    case when c.same then format('%s is already covered by the lease "%s"', c.place_name, c.premises)
         when c.inside then format('%s is part of %s, which the lease "%s" covers already', c.place_name, c.other_name, c.premises)
         else format('%s is part of %s, and the lease "%s" covers it already', c.other_name, c.place_name, c.premises) end);
end;
$function$
