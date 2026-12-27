-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_customer_address(p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with typed as (
    select a.email
      from public.invoices i
      left join lateral (
        select e.email
          from (values (1, public.member_record_kept(i.member_id)), (2, i.member_id)) r(n, id)
          join public.members m on m.id = r.id
          left join public.billing_parties b on b.member_id = m.id and b.workspace_id = i.workspace_id
          left join public.profiles p on p.id = m.user_id and not public.member_profile_closed(m.id)
          left join public.managed_identities mi on mi.member_id = m.id and mi.workspace_id = i.workspace_id and not public.member_profile_closed(m.id)
          cross join lateral (select coalesce(nullif(btrim(b.email), ''),
                    case when m.user_id is not null then nullif(btrim(p.email), '')
                         else nullif(btrim(mi.identity ->> 'email'), '') end) as email) e
         where e.email is not null
         order by r.n limit 1) a on true
     where i.id = p_invoice_id
  ), judged as (
    select t.email, t.email ~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$'
                    and t.email !~ '[\r\n]' as fits
      from typed t
  )
  select jsonb_build_object('address', case when j.fits then j.email end,
                            'problem', case when not j.fits then j.email end)
    from judged j
$function$
