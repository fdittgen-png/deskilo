-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_written_alike(p_workspace uuid, p_kind text, p_rows uuid[], p_except uuid[])
 RETURNS TABLE(id uuid, remarks jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with entered as materialized (
    select r.id, n.alike, n.value
      from public.take_on_rows r
      cross join lateral (values
        ('name', public.take_on_alike(r.data ->> case when p_kind = 'customers' then 'company' else 'name' end)),
        ('name', public.take_on_alike(concat(r.data ->> 'first_name', r.data ->> 'last_name'))),
        ('email', lower(btrim(r.data ->> case when p_kind = 'customers' then 'email' else 'contact' end)))) n(alike, value)
     where r.id = any (p_rows)
  ), held as materialized (
    select p.member_id record_id, n.alike, n.value,
           case when m.status = 'customer' then 'customer' when m.status = 'exited' then 'former_member'
                when m.origin = 'guest' and m.user_id is null then 'client' else 'member' end as kind
      from public.billing_parties p join public.members m on m.id = p.member_id
      cross join lateral (values ('name', public.take_on_alike(p.company)),
                                 ('name', public.take_on_alike(concat(p.first_name, p.last_name))),
                                 ('email', lower(btrim(p.email)))) n(alike, value)
     where p_kind = 'customers' and p.workspace_id = p_workspace and p.member_id <> all (p_except) and public.member_is_somebody(m)
    union all
    select s.id, n.alike, n.value, 'supplier'
      from public.suppliers s
      cross join lateral (values ('name', public.take_on_alike(s.name)), ('email', lower(btrim(s.contact)))) n(alike, value)
     where p_kind = 'suppliers' and s.workspace_id = p_workspace and s.id <> all (p_except)
  ), found as (
    select f.*, row_number() over (partition by f.id order by f.alike, f.record_id) n
      -- a record that has both the name and the address of the line is said once, by the address
      from (select distinct on (e.id, h.record_id) e.id, h.alike, h.record_id, h.kind
              from entered e join held h on h.alike = e.alike and h.value = e.value
             where e.value <> '' and (e.alike = 'name' or e.value like '%@%')
             order by e.id, h.record_id, h.alike) f
  )
  select f.id, jsonb_agg(jsonb_build_object('alike', f.alike, 'record_id', f.record_id, 'kind', f.kind,
                           'strength', case f.alike when 'email' then 'probably' else 'name_only' end, 'relation', 'same') order by f.n)
    from found f where f.n <= public.same_person_hit_limit() group by f.id;
$function$
