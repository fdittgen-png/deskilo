-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_place_set_v1(p_terminal_id uuid, p_place_kind text, p_place_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_row public.till_terminals;
begin
  select * into v_row from public.till_terminals where id = p_terminal_id for update;
  if v_row.id is null then
    raise exception 'only the owner connects, approves or removes a till board' using errcode = 'DKN01';
  end if;
  perform public.till_terminal_owner(v_row.workspace_id);
  if v_row.status = 'revoked' then
    return false;
  end if;
  if p_place_id is null or public.till_terminal_place_name(v_row.workspace_id, p_place_kind, p_place_id) is null then
    perform public.refuse('DKL02', '{"reason": "place"}'::jsonb, 'a seat display shows a place of this business');
  end if;
  if v_row.pending_payment is not null then
    perform public.refuse('DKL02', '{"reason": "pending_payment"}'::jsonb, 'a board keeping a payment stays a till until it is settled');
  end if;
  update public.till_terminal_leases set revoked_at = now(), revoked_reason = 'by_owner', token_ciphertext = null, token_nonce = null
   where terminal_id = v_row.id and revoked_at is null;
  update public.till_terminals set purpose = 'seat_display', tag_item_id = null, place_kind = p_place_kind, place_id = p_place_id
   where id = v_row.id;
  return true;
end;
$function$
