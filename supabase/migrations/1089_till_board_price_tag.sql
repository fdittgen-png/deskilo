-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two columns on the till boards, a till by default; three functions restated from their live definitions at 1085)
--
-- #4472 -- a till board may be a price tag: it shows one item of its business, its name and its price, and sells
-- nothing. The owner chooses a board's purpose and, for a tag, the item (till_terminal_purpose_set_v1). The board reads
-- that one item with its own proof (till_terminal_tag_v1, the service role only): never another item, a price list, a
-- receipt or a person. A tag asks for no cashier: till_terminal_proven refuses it, so it gets no lease and no command.
--
-- audience: all row readers (till_terminals has no grant to any client role: only its definer functions read it)

alter table public.till_terminals
  add column purpose text not null default 'till' check (purpose in ('till', 'price_tag')),
  add column tag_item_id uuid,
  add constraint till_terminals_tag_item foreign key (workspace_id, tag_item_id)
    references public.services (workspace_id, id) on delete set null (tag_item_id),
  add constraint till_terminals_tag_item_purpose check (tag_item_id is null or purpose = 'price_tag');

comment on column public.till_terminals.purpose is
  '#4472 -- till: the board sells as a cashier; price_tag: it shows tag_item_id, its name and price, and sells nothing.';

-- the owner chooses what a board is for; a tag names one sellable item of the same business
create or replace function public.till_terminal_purpose_set_v1(p_terminal_id uuid, p_purpose text, p_item_id uuid)
returns boolean
language plpgsql
security definer
set search_path to ''
as $fn$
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
  update public.till_terminals set purpose = p_purpose, tag_item_id = p_item_id where id = v_row.id;
  return true;
end;
$fn$;
revoke execute on function public.till_terminal_purpose_set_v1(uuid, text, uuid) from public, anon;
grant execute on function public.till_terminal_purpose_set_v1(uuid, text, uuid) to authenticated;

-- what a price tag reads: its one item's name and price and its business's currency; nothing when it has none
create or replace function public.till_terminal_tag_v1(p_device_id uuid, p_secret text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $fn$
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
  select jsonb_build_object('name', s.name, 'price_minor', s.price_cents, 'currency', w.currency_code) into v_item
    from public.services s
    join public.workspaces w on w.id = s.workspace_id
   where s.workspace_id = v_row.workspace_id and s.id = v_row.tag_item_id and s.active and s.sellable;
  return jsonb_build_object('ok', true, 'item', v_item);
end;
$fn$;
revoke execute on function public.till_terminal_tag_v1(uuid, text) from public, anon, authenticated;
grant execute on function public.till_terminal_tag_v1(uuid, text) to service_role;

-- a price tag asks for no cashier: no lease, no command
-- restates 0995 (till_terminal_proven, its live definition at 1085): a price tag is refused a lease
create or replace function public.till_terminal_proven(p_device_id uuid, p_secret text, OUT terminal public.till_terminals, OUT reason text)
 RETURNS record
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
  if p_device_id is null or coalesce(p_secret, '') !~ '^[0-9a-fA-F]{64}$' then
    reason := 'pair_proof_invalid';
    return;
  end if;
  select * into terminal from public.till_terminals t
   where t.device_id = p_device_id
     and t.secret_hash = encode(extensions.digest(decode(lower(p_secret), 'hex'), 'sha256'), 'hex')
   order by (t.status = 'paired') desc, t.claimed_at desc
   limit 1;
  if terminal.id is null then reason := 'pair_proof_invalid';
  elsif terminal.status = 'revoked' then reason := 'device_revoked';
  elsif terminal.status <> 'paired' then reason := 'pair_pending';
  elsif not public.feature_effective(terminal.workspace_id, 'counterEmbeddedTerminal') then reason := 'feature_off';
  elsif terminal.purpose <> 'till' then reason := 'purpose_price_tag';
  end if;
end;
$function$;
revoke execute on function public.till_terminal_proven(uuid, text) from public, anon, authenticated;

-- the owner's list names each board's purpose and its item
-- restates 1061 (till_terminals_v1, its live definition at 1085): the purpose and the item added to each row
CREATE OR REPLACE FUNCTION public.till_terminals_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'counterEmbeddedTerminal',
    'not allowed to see the till boards', 'till boards are off in this business');
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', d.id, 'till_id', d.till_id, 'till_name', t.name, 'device_id', d.device_id,
             'board_profile', d.board_profile, 'fingerprint', d.fingerprint, 'firmware', d.firmware,
             'status', d.status, 'claimed_at', d.claimed_at, 'approved_at', d.approved_at,
             'last_seen_at', d.last_seen_at,
             'cashier_asked', d.status = 'paired' and public.till_terminal_cashier_asked(d.id),
             'lease', public.till_terminal_lease_shown(public.till_terminal_current_lease(d.id)),
             'pending', case when d.pending_payment is null then null
                             else d.pending_payment || jsonb_build_object('since', d.pending_since) end,
             'purpose', d.purpose, 'tag_item_id', d.tag_item_id,
             'tag_item_name', (select s.name from public.services s where s.workspace_id = d.workspace_id and s.id = d.tag_item_id))
             order by d.claimed_at desc, d.id)
      from public.till_terminals d
      join public.counter_tills t on t.workspace_id = d.workspace_id and t.id = d.till_id
     where d.workspace_id = p_workspace_id and d.status <> 'revoked'), '[]'::jsonb);
end;
$function$;
revoke execute on function public.till_terminals_v1(uuid) from public, anon;
grant execute on function public.till_terminals_v1(uuid) to authenticated;

-- whom may sell sees the tills only: a price tag sells nothing
-- restates 1002 (till_terminal_cashier_boards_v1, its live definition at 1085): price tags left out
CREATE OR REPLACE FUNCTION public.till_terminal_cashier_boards_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me uuid;
begin
  v_me := public.command_actor(p_workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', d.id, 'till_id', d.till_id, 'till_name', t.name, 'device_id', d.device_id,
             'fingerprint', d.fingerprint,
             'cashier_asked', public.till_terminal_cashier_asked(d.id),
             'lease', public.till_terminal_lease_shown(l),
             'mine', l.id is not null and l.member_id = v_me) order by t.name, d.id)
      from public.till_terminals d
      join public.counter_tills t on t.workspace_id = d.workspace_id and t.id = d.till_id
      left join lateral (select * from public.till_terminal_current_lease(d.id)) l on true
     where d.workspace_id = p_workspace_id and d.status = 'paired' and d.purpose = 'till'), '[]'::jsonb);
end;
$function$;
revoke execute on function public.till_terminal_cashier_boards_v1(uuid) from public, anon;
grant execute on function public.till_terminal_cashier_boards_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1089);
