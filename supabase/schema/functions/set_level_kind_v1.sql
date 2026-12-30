-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_level_kind_v1(p_workspace_id uuid, p_level_id uuid, p_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare l public.levels;
begin
  perform public.room_actor(p_workspace_id);
  if p_kind not in ('own', 'external') then raise exception 'the kind is own or external'; end if;
  select * into l from public.levels where id = p_level_id and workspace_id = p_workspace_id for update;
  if l.id is null then raise exception 'unknown level'; end if;
  if l.kind <> p_kind then
    if p_kind = 'own' and exists (
        select 1 from public.room_rentals r join public.offices o on o.id = r.office_id
         where o.level_id = l.id) then
      raise exception 'end the rentals of this level first';
    end if;
    if p_kind = 'external' and exists (
        select 1 from public.reservations v
         where v.workspace_id = p_workspace_id and v.status in ('reserved', 'checked_in')
           and v.ends_at > public.business_now(p_workspace_id)
           and coalesce(v.level_id, (select o.level_id from public.offices o where o.id =
                 coalesce(v.office_id, (select d.office_id from public.desks d where d.id =
                   coalesce(v.desk_id, (select s.desk_id from public.seats s where s.id = v.seat_id)))))) = l.id) then
      raise exception 'cancel the upcoming bookings of this level first';
    end if;
    update public.levels set kind = p_kind where id = l.id;
  end if;
  return jsonb_build_object('level_id', l.id, 'kind', p_kind);
end;
$function$
