-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- A building is one site with all of its mapped levels. A missing fee,
-- conflicting reservation or changed quote rolls the entire transaction back.
create function public.site_rental_book_v1(
  p_workspace_id uuid, p_request_id uuid, p_customer_id uuid, p_site_id uuid,
  p_starts_at timestamptz, p_ends_at timestamptz, p_levels jsonb
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  previous jsonb;
  building public.sites;
  floor_id uuid;
  answer jsonb;
  booked jsonb := '[]'::jsonb;
  total bigint := 0;
begin
  if auth.uid() is null or public.mcp_is_delegated() or not public.has_permission(p_workspace_id,'manageBilling')
    or not public.feature_effective(p_workspace_id,'spaceRental') or not public.feature_effective(p_workspace_id,'billingCustomers')
    or not public.feature_effective(p_workspace_id,'placeBooking') then
    raise exception 'rental denied' using errcode='DKN01';
  end if;
  if jsonb_typeof(p_levels) is distinct from 'object' or p_levels='{}'::jsonb or p_starts_at is null
     or p_ends_at is null or p_ends_at<=p_starts_at then raise exception 'invalid rental' using errcode='DKK41'; end if;
  previous := public.command_request_begin(p_workspace_id,p_request_id,'space_rental_book',
    md5(jsonb_build_array('whole-site',auth.uid(),p_customer_id,p_site_id,p_starts_at,p_ends_at,p_levels)::text));
  if previous is not null then return previous; end if;
  select * into strict building from public.sites where workspace_id=p_workspace_id and id=p_site_id for update;
  for floor_id in select l.id from public.levels l where l.workspace_id=p_workspace_id
      and (l.site_id=p_site_id or (l.site_id is null and building.is_default)) order by l.id for update
  loop
    if not (p_levels ? floor_id::text) then raise exception 'site changed' using errcode='DKK41'; end if;
    answer := public.space_rental_book_v2(p_workspace_id,gen_random_uuid(),p_customer_id,'level',floor_id,
      p_starts_at,null,null,p_ends_at);
    if (answer->>'amount_cents')::bigint is distinct from (p_levels->>floor_id::text)::bigint then
      raise exception 'price changed' using errcode='DKK38';
    end if;
    booked := booked || jsonb_build_array(answer->>'reservation_id');
    total := total + (answer->>'amount_cents')::bigint;
  end loop;
  if jsonb_array_length(booked)<>(select count(*) from jsonb_object_keys(p_levels)) then
    raise exception 'site changed' using errcode='DKK41';
  end if;
  return public.command_request_end(p_workspace_id,p_request_id,
    jsonb_build_object('reservations',booked,'amount_cents',total,'ends_at',p_ends_at));
end $$;
revoke all on function public.site_rental_book_v1(uuid,uuid,uuid,uuid,timestamptz,timestamptz,jsonb) from public,anon;
grant execute on function public.site_rental_book_v1(uuid,uuid,uuid,uuid,timestamptz,timestamptz,jsonb) to authenticated;
