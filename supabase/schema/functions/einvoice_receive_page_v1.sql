-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_receive_page_v1(p_workspace_id uuid, p_lease_token uuid, p_step text, p_cursor text, p_highest timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  -- A time this far ahead of the clock here is not the time of a flow that exists: it would skip those that come next.
  c_ahead constant interval := make_interval(days => 1);
  v_highest timestamptz := case when p_highest <= now() + c_ahead then p_highest end;
begin
  if p_step is null or p_step not in ('next', 'end', 'restart') or (p_step = 'next') <> (p_cursor is not null) then
    raise exception 'unknown step' using errcode = 'DK409';
  end if;
  if not public.einvoice_receive_leased(p_workspace_id, p_lease_token) then return false; end if;
  -- greatest() passes over a null: a page without a usable time leaves the highest as it was
  update public.einvoice_receive_states
     set read_position = case when p_step = 'end' then greatest(read_position, search_highest, v_highest) else read_position end,
         search_cursor = p_cursor,
         search_highest = case when p_step = 'next' then greatest(search_highest, v_highest) end
   where workspace_id = p_workspace_id;
  return true;
end;
$function$
