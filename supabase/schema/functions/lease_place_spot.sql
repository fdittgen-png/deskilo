-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_place_spot(p_workspace_id uuid, p_kind text, p_id uuid, OUT ids uuid[], OUT names text[], OUT spot text[])
 RETURNS record
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select array_agg(p.id order by p.depth), array_agg(p.name order by p.depth), array_agg(r.rank || p.id::text order by p.depth)
    -- now: whoever asks for another day reads floor_site_spans beside it
    from public.place_path(p_workspace_id, p_kind, p_id, null) p
    cross join lateral (select case p.kind
      when 'seat' then (select lpad(s.y::text, 10, '0') || lpad(s.x::text, 10, '0') from public.seats s where s.id = p.id)
      when 'desk' then (select lpad(d.y::text, 10, '0') || lpad(d.x::text, 10, '0') from public.desks d where d.id = p.id)
      when 'office' then (select lpad(o.y::text, 10, '0') || lpad(o.x::text, 10, '0') from public.offices o where o.id = p.id)
      -- a sort order may be negative
      when 'level' then (select lpad((l.sort_order + 2147483648)::text, 10, '0') from public.levels l where l.id = p.id)
      else (select case when s.is_default then '0' else '1' end || lpad((s.sort_order + 2147483648)::text, 10, '0') || s.name
              from public.sites s where s.id = p.id) end as rank) r
$function$
