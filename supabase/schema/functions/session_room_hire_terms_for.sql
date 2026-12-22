-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_terms_for(p_workspace_id uuid, p_room_id uuid, p_purpose text, p_practitioner_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_me uuid, p_reservation_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_own boolean := public.session_room_hire_by_practitioner(p_workspace_id, p_practitioner_id, p_me);
  v_r public.session_room_reservations;
  v_old public.session_room_hires;
  v_terms jsonb;
  v_no_longer boolean;
begin
  select * into v_r from public.session_room_reservations x where x.workspace_id = p_workspace_id and x.id = p_reservation_id;
  select * into v_old from public.session_room_hires h
   where h.workspace_id = p_workspace_id and h.reservation_id = p_reservation_id and h.superseded_at is null;
  v_no_longer := v_r.id is not null and p_ends_at - p_starts_at <= v_r.ends_at - v_r.starts_at;
  if not v_own and v_no_longer and v_old.id is null then
    return null;
  end if;
  v_terms := public.session_room_hire_terms(p_workspace_id, p_room_id, p_purpose, p_practitioner_id, p_starts_at, p_ends_at);
  if v_terms is null then
    return null;
  elsif v_own then
    -- least() passes over the null of a deadline not missed
    return v_terms || jsonb_build_object('cancel_until',
      least((v_terms ->> 'cancel_until')::timestamptz, public.session_room_hire_deadline_kept(v_r, p_me)));
  end if;
  v_terms := v_terms || jsonb_build_object('cancel_until', p_starts_at);
  if v_no_longer and v_old.currency = v_terms ->> 'currency' and v_old.amount_minor < (v_terms ->> 'amount_minor')::bigint then
    v_terms := v_terms || jsonb_build_object('line_id', v_old.price_line_id, 'owner_kind', v_old.owner_kind, 'unit', v_old.unit,
      'units', v_old.units, 'amount_minor', v_old.amount_minor);
    -- three hours paid for two are one amount on the invoice, not three hours
    v_terms := v_terms || case when p_ends_at - p_starts_at = v_r.ends_at - v_r.starts_at
      then jsonb_build_object('mode', v_old.mode, 'unit_price_minor', v_old.unit_price_minor)
      else jsonb_build_object('mode', 'flat', 'unit_price_minor', v_old.amount_minor) end;
  end if;
  return v_terms;
end;
$function$
