-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_reservation_once(p_client_request_id uuid, p_workspace_id uuid, p_seat_id uuid DEFAULT NULL::uuid, p_desk_id uuid DEFAULT NULL::uuid, p_office_id uuid DEFAULT NULL::uuid, p_level_id uuid DEFAULT NULL::uuid, p_starts_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_ends_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_check_in boolean DEFAULT false)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_claimed int := 0;
  v_owner uuid;
  v_existing uuid;
  v_stored text;
  v_digest text;
  v_id uuid;
begin
  if p_client_request_id is null then
    raise exception 'a replayable booking needs a request id';
  end if;
  select * into v_member from public.members
   where workspace_id = p_workspace_id and user_id = auth.uid()
     and status = 'active';
  if v_member.id is null then raise exception 'not an active member' using errcode = 'DKK27'; end if;
  if not public.feature_effective(p_workspace_id, 'placeBooking') then
    raise exception 'place booking is off in this workspace' using errcode = '55000';
  end if;

  v_digest := public.reservation_request_digest(p_seat_id, p_desk_id, p_office_id, p_level_id,
                                                p_starts_at, p_ends_at, p_check_in);
  insert into public.reservation_requests
    (workspace_id, client_request_id, member_id, payload_digest)
  values (p_workspace_id, p_client_request_id, v_member.id, v_digest)
  on conflict do nothing;
  get diagnostics v_claimed = row_count;

  if v_claimed = 0 then
    select reservation_id, member_id, payload_digest into v_existing, v_owner, v_stored
      from public.reservation_requests
     where workspace_id = p_workspace_id
       and client_request_id = p_client_request_id;
    if v_owner is distinct from v_member.id then
      raise exception 'that request id belongs to another member';
    end if;
    -- #1855 -- a replay certifies only the booking it was made for.
    if v_stored is null then
      raise exception 'that request id predates payload checks: look the booking up instead of replaying it';
    end if;
    if v_stored <> v_digest then
      raise exception 'that request id was used for a different booking';
    end if;
    if v_existing is null then
      raise exception 'that booking is already being made';
    end if;
    return v_existing;
  end if;

  v_id := public.create_reservation(
    p_workspace_id, p_seat_id, p_office_id, p_starts_at, p_ends_at,
    p_check_in, p_level_id, p_desk_id);

  update public.reservation_requests set reservation_id = v_id
   where workspace_id = p_workspace_id
     and client_request_id = p_client_request_id;
  return v_id;
end;
$function$
