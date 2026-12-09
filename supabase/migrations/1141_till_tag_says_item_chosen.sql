-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one key added to the price tag's answer; nothing removed)
--
-- #4472 -- a price tag whose item is no longer sold said "No item chosen for this tag": the board's read answered
-- item = null both when the owner chose no item and when the chosen item stopped being sold (inactive or not
-- sellable). The answer now also says whether an item was chosen (`chosen`), so the board says "No longer for sale"
-- for the second. Nothing else of the item is read or answered.
--
-- The body is the LIVE dev body (pg_get_functiondef at schema 1137, md5 593521ee66a7b5677397930f964e38cd), carried
-- whole; the one change is the `chosen` key of the last answer.
--
-- audience: all row readers (till_terminals has no grant to any client role: only its definer functions read it)

-- restates 1096
CREATE OR REPLACE FUNCTION public.till_terminal_tag_v1(p_device_id uuid, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_row public.till_terminals;
  v_item jsonb;
begin
  if p_device_id is null or coalesce(p_secret, '') !~ '^[0-9a-fA-F]{64}$' then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  end if;
  select * into v_row from public.till_terminals t
   where t.device_id = p_device_id
     and t.secret_hash = encode(extensions.digest(decode(lower(p_secret), 'hex'), 'sha256'), 'hex')
   order by (t.status = 'paired') desc, t.claimed_at desc
   limit 1;
  if v_row.id is null then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  elsif v_row.status = 'revoked' then
    return jsonb_build_object('ok', false, 'reason', 'device_revoked');
  elsif v_row.status <> 'paired' then
    return jsonb_build_object('ok', false, 'reason', 'pair_pending');
  elsif not public.feature_effective(v_row.workspace_id, 'counterEmbeddedTerminal') then
    return jsonb_build_object('ok', false, 'reason', 'feature_off');
  elsif v_row.purpose <> 'price_tag' then
    return jsonb_build_object('ok', false, 'reason', 'purpose_till');
  end if;
  update public.till_terminals set last_seen_at = now() where id = v_row.id;
  -- #4681: while a promotion runs the tag shows its price, and the regular price beside it, struck through
  select jsonb_build_object('name', s.name, 'price_minor', coalesce(public.item_promo_price(s), s.price_cents),
                            'currency', w.currency_code)
         || case when public.item_promo_price(s) is not null then jsonb_build_object('regular_minor', s.price_cents)
                 else '{}'::jsonb end
    into v_item
    from public.services s
    join public.workspaces w on w.id = s.workspace_id
   where s.workspace_id = v_row.workspace_id and s.id = v_row.tag_item_id and s.active and s.sellable;
  -- #4472: whether an item was chosen, so an item no longer sold is said as such, not as "no item chosen"
  return jsonb_build_object('ok', true, 'item', v_item, 'chosen', v_row.tag_item_id is not null);
end;
$function$;

revoke execute on function public.till_terminal_tag_v1(uuid, text) from public, anon, authenticated;
grant execute on function public.till_terminal_tag_v1(uuid, text) to service_role;

select public.set_deskilo_schema_version(1141);
