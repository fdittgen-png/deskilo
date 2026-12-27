-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.linked_rentals_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.command_actor(p_workspace_id, 'managePurchases', null,
    'only whoever manages the purchases reads what this business rents');
  return coalesce((
    select jsonb_agg(jsonb_build_object('link_id', l.id, 'business', w.name, 'rentals', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'place', coalesce(public.mcp_place_label(r.seat_id, r.desk_id, r.office_id, r.level_id),
                                        public.reservation_charge_place_day(c) ->> 'place', ''),
                      'from', r.starts_at, 'until', r.ends_at, 'charge_cents', c.amount_cents, 'currency', w.currency_code)
                      order by r.starts_at desc, r.id)
               from public.reservations r
               left join public.reservation_charges c on c.reservation_id = r.id and c.reversed_at is null
              where r.workspace_id = l.workspace_id and r.member_id = l.member_id and r.status <> 'cancelled'
                and (r.rented or c.id is not null)
                -- the whole day of the confirmation, where the place is
                and r.ends_at > date_trunc('day', coalesce(l.decided_at, l.requested_at), w.timezone)), '[]'::jsonb))
             order by w.name, l.id)
      from public.billing_party_links l join public.workspaces w on w.id = l.workspace_id
     where l.target_workspace_id = p_workspace_id and l.state = 'confirmed'), '[]'::jsonb);
end;
$function$
