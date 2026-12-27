-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_customers_v1(p_workspace uuid, p_include_one_time boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.billing_customers_readable(p_workspace) then
    raise exception 'reading billing customers needs its right' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(public.billing_party_json(b)
                     || jsonb_build_object('status', m.status, 'capacity', m.customer_capacity,
                                           'customer_only', m.status = 'customer',
                                           -- a customer who was a member, and until when
                                           'former_member', m.status = 'exited',
                                           'left_on', case when m.status = 'exited' then public.member_left_on(m.id) end,
                                           'payment_method', m.default_payment_method,
                                           'archived', b.archived_at is not null,
                                           'one_time', m.one_time,
                                           'group', (select public.customer_group_json(g) from public.customer_groups g
                                                      where g.id = m.customer_group_id))
                     order by lower(b.company), lower(b.last_name), b.member_id)
      from public.billing_parties b join public.members m on m.id = b.member_id
     where b.workspace_id = p_workspace and m.joined_into is null
       and not (m.status = 'exited' and public.member_erased(m.id))
       -- a customer met once is not one to choose again until the seller keeps it
       and (coalesce(p_include_one_time, false) or not m.one_time)), '[]'::jsonb);
end
$function$
