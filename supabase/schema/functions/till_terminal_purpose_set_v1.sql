-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_purpose_set_v1(p_terminal_id uuid, p_purpose text, p_item_id uuid)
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
  if p_purpose is null or p_purpose not in ('till', 'price_tag') or (p_purpose = 'till' and p_item_id is not null) then
    perform public.refuse('DKL02', '{"reason": "purpose"}'::jsonb, 'a board is a till, or a price tag of one item');
  end if;
  if p_item_id is not null and not exists (
       select 1 from public.services s
        where s.workspace_id = v_row.workspace_id and s.id = p_item_id and s.active and s.sellable) then
    perform public.refuse('DKL02', '{"reason": "item"}'::jsonb, 'a price tag shows an item this business sells');
  end if;
  if p_purpose = 'price_tag' and v_row.pending_payment is not null then
    perform public.refuse('DKL02', '{"reason": "pending_payment"}'::jsonb, 'a board keeping a payment stays a till until it is settled');
  end if;
  if p_purpose = 'price_tag' then
    update public.till_terminal_leases set revoked_at = now(), revoked_reason = 'by_owner', token_ciphertext = null, token_nonce = null
     where terminal_id = v_row.id and revoked_at is null;
  end if;
  update public.till_terminals set purpose = p_purpose, tag_item_id = p_item_id, place_kind = null, place_id = null where id = v_row.id;
  return true;
end;
$function$
