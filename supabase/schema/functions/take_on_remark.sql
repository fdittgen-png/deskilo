-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_remark(p_workspace uuid, p_kind text, p_rows uuid[])
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with entered as (
    select r.id, n.alike, n.value
      from public.take_on_rows r
      cross join lateral (values
        ('name', public.take_on_alike(r.data ->> case when p_kind = 'customers' then 'company' else 'name' end)),
        ('name', public.take_on_alike(concat(r.data ->> 'first_name', r.data ->> 'last_name'))),
        ('email', lower(btrim(r.data ->> case when p_kind = 'customers' then 'email' else 'contact' end)))) n(alike, value)
     where r.id = any (p_rows)
  ), held as (
    select p.member_id record_id, n.alike, n.value
      from public.billing_parties p
      cross join lateral (values ('name', public.take_on_alike(p.company)),
                                 ('name', public.take_on_alike(concat(p.first_name, p.last_name))),
                                 ('email', lower(btrim(p.email)))) n(alike, value)
     where p_kind = 'customers' and p.workspace_id = p_workspace
       and p.member_id not in (select public.take_on_withdrawn(p_workspace, 'customers'))
    union all
    select s.id, n.alike, n.value
      from public.suppliers s
      cross join lateral (values ('name', public.take_on_alike(s.name)), ('email', lower(btrim(s.contact)))) n(alike, value)
     where p_kind = 'suppliers' and s.workspace_id = p_workspace
       and s.id not in (select public.take_on_withdrawn(p_workspace, 'suppliers'))
  ), found as (
    select f.id, f.alike, f.record_id, row_number() over (partition by f.id order by f.alike, f.record_id) n
      from (select distinct e.id, h.alike, h.record_id from entered e join held h on h.alike = e.alike and h.value = e.value
             -- the contact of a supplier is a free text: only an address in it is compared
             where e.value <> '' and (e.alike = 'name' or e.value like '%@%')) f
  )
  update public.take_on_rows r set remarks = x.remarks
    from (select id, jsonb_agg(jsonb_build_object('alike', alike, 'record_id', record_id) order by n) remarks
            from found where n <= 5 group by id) x
   where r.id = x.id;
$function$
