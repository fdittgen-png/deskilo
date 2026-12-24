-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no table and no column; two functions take one more parameter with a default, so the call of an app of the last
--  release answers as before, with one more key; two lists carry one more key where there is something to say; three new
--  functions a person calls and six the server keeps to itself; the sending of a message keeps every rule it had)
--
-- One decision links two businesses in both directions, and each can use the link.
--
--   * decide_billing_party_link_v1 and decide_party_link_v1 take p_mirror: 'none', 'new', or the id of a record of the
--     business that decides. With a record the opposite link is written as confirmed in the same transaction: whoever
--     asked agreed to the relation by asking, whoever decides agrees by deciding. 'new' makes the record from what the
--     other business prints on its invoices, through the function that saves such a record and with its rights. What was
--     not made is said in the answer, and the decision stands all the same.
--   * business_card_v1: what the linked business states about itself, while the link is confirmed.
--   * The business that asked is told the answer once, in the two notices that exist. The notice is ended when it is
--     written: nobody has to act on it.
--   * The lists of the links asked of a business name the record that carries the asking business's tax number.
--   * open_linked_business_conversation_v1: a message to the person who confirmed the link on the other side.
--   * linked_rentals_v1: what a business rents from those that hold it as a linked customer.

-- What a business states about itself: the columns an invoice prints for the seller at its default site.
create or replace function public.business_card_of(p_workspace_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
           'legal_name', w.name,
           'street', coalesce(nullif(w.street, ''), coalesce(w.address, '')),
           'postal_code', coalesce(w.postal_code, ''),
           'city', coalesce(w.city, ''),
           'country_code', coalesce(w.country_code, ''),
           'vat_id', coalesce(w.vat_id, ''),
           'legal_id', coalesce(w.legal_id, ''),
           'currency', w.currency_code,
           'charges_vat', public.workspace_charges_vat(w.id))
    from public.workspaces w where w.id = p_workspace_id
$fn$;
revoke execute on function public.business_card_of(uuid) from public, anon, authenticated;

-- A link of either table that the caller may use from the asking side: confirmed, and on a record the caller may read.
-- Every other case is one refusal, so an id tells nothing.
create or replace function public.business_link_in_use(p_link_id uuid)
returns table (workspace_id uuid, target_workspace_id uuid, decided_by uuid)
language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is not null and not public.mcp_is_delegated() then
    return query
      select l.workspace_id, l.target_workspace_id, d.decided_by
        from public.billing_party_links l left join public.billing_party_link_decisions d on d.link_id = l.id
       where l.id = p_link_id and l.state = 'confirmed' and public.billing_customers_readable(l.workspace_id)
      union all
      select l.workspace_id, l.target_workspace_id, d.decided_by
        from public.party_links l left join public.party_link_decisions d on d.link_id = l.id
       where l.id = p_link_id and l.state = 'confirmed'
         and public.has_permission(l.workspace_id, public.party_link_right(l.subject_kind));
    if found then
      return;
    end if;
  end if;
  raise exception 'unknown link subject' using errcode = 'DKU04';
end;
$fn$;
revoke execute on function public.business_link_in_use(uuid) from public, anon, authenticated;

-- The details of the business a customer, a supplier or a teacher is linked with, for whoever may read that record.
create or replace function public.business_card_v1(p_link_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select public.business_card_of(u.target_workspace_id) from public.business_link_in_use(p_link_id) u
$fn$;
revoke execute on function public.business_card_v1(uuid) from public, anon;
grant execute on function public.business_card_v1(uuid) to authenticated;

-- Tells the business that asked what was answered: once, to the person who asked, or to its owner when that person is no
-- longer there. The link has its own key here, because the notice of the business asked is found by the key 'link'.
create or replace function public.business_link_tells_asker(
  p_type text, p_link_id uuid, p_workspace_id uuid, p_asked_by uuid, p_state text)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_to uuid;
begin
  select m.id into v_to from public.members m
   where m.workspace_id = p_workspace_id and m.status = 'active' and (m.id = p_asked_by or m.is_owner)
   order by (m.id is not distinct from p_asked_by) desc, m.joined_at, m.id limit 1;
  if v_to is null then
    return;
  end if;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (p_workspace_id, p_type, 'created', v_to, v_to,
          jsonb_build_object('answered_link', p_link_id, 'answer', p_state, 'ended', p_state, 'ended_at', now()), 'applied');
end;
$fn$;
revoke execute on function public.business_link_tells_asker(text, uuid, uuid, uuid, text) from public, anon, authenticated;

-- Writes the opposite link of one record as confirmed and answers its id; null when the one this link once made was
-- ended. A live link of the record to that business is used: a requested one is confirmed, a confirmed one is left.
create or replace function public.business_link_mirror_put(
  p_kind text, p_mine uuid, p_other uuid, p_record uuid, p_me uuid, p_asked_by uuid, p_request uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_id uuid;
  v_state text;
begin
  if p_kind = 'supplier' then
    select id, state into v_id, v_state from public.party_links
     where supplier_id = p_record and target_workspace_id = p_other and state in ('requested', 'confirmed') for update;
    if v_state = 'confirmed' then
      return v_id;
    end if;
    if v_id is not null then
      update public.party_links set state = 'confirmed', decided_at = now() where id = v_id;
    else
      insert into public.party_links (workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id,
                                      requested_by, decided_at)
      values (p_mine, 'supplier', p_record, p_other, 'confirmed', p_request, p_me, now())
      on conflict (workspace_id, request_id) do nothing
      returning id into v_id;
    end if;
    if v_id is not null then
      insert into public.party_link_decisions (link_id, workspace_id, decided_by) values (v_id, p_other, p_asked_by)
      on conflict (link_id) do update set decided_by = excluded.decided_by;
    end if;
  else
    select id, state into v_id, v_state from public.billing_party_links
     where member_id = p_record and target_workspace_id = p_other and state in ('requested', 'confirmed') for update;
    if v_state = 'confirmed' then
      return v_id;
    end if;
    if v_id is not null then
      update public.billing_party_links set state = 'confirmed', decided_at = now() where id = v_id;
    else
      insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, state, request_id,
                                              requested_by, decided_at)
      values (p_mine, p_record, p_other, 'confirmed', p_request, p_me, now())
      on conflict (workspace_id, request_id) do nothing
      returning id into v_id;
    end if;
    if v_id is not null then
      insert into public.billing_party_link_decisions (link_id, workspace_id, decided_by) values (v_id, p_other, p_asked_by)
      on conflict (link_id) do update set decided_by = excluded.decided_by;
    end if;
  end if;
  return v_id;
end;
$fn$;
revoke execute on function public.business_link_mirror_put(text, uuid, uuid, uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- The opposite direction of a confirmed link, as the business that decided it (p_mine) asked for it: what was made or
-- linked, or why nothing was. p_kind is what the other business becomes here: a supplier or a customer. It never
-- refuses: the decision it belongs to stands.
create or replace function public.business_link_mirror(
  p_kind text, p_link_id uuid, p_mine uuid, p_other uuid, p_me uuid, p_asked_by uuid, p_mirror text, p_again boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_request uuid := md5('business-link-mirror:' || p_link_id)::uuid;
  v_card jsonb;
  v_record uuid;
  v_link uuid;
  v_live text;
  v_new boolean := p_mirror = 'new';
begin
  if p_mirror = 'none' then
    return jsonb_build_object('state', 'none');
  end if;
  if not public.has_permission(p_mine, case p_kind when 'supplier' then 'managePurchases' else 'manageBillingCustomers' end) then
    return jsonb_build_object('state', 'not_made', 'reason', 'right');
  end if;
  -- the two businesses may already be linked this way: the same decision again, and a new record, make no second one
  if p_kind = 'supplier' then
    select supplier_id, state into v_record, v_live from public.party_links
     where workspace_id = p_mine and target_workspace_id = p_other and subject_kind = 'supplier'
       and state in ('requested', 'confirmed') order by state, requested_at, id limit 1;
  else
    select member_id, state into v_record, v_live from public.billing_party_links
     where workspace_id = p_mine and target_workspace_id = p_other
       and state in ('requested', 'confirmed') order by state, requested_at, id limit 1;
  end if;
  if v_new and v_record is not null then
    v_new := false;
  elsif not v_new and not (p_again and v_live is not distinct from 'confirmed') then
    v_record := p_mirror::uuid;
    if (p_kind = 'supplier' and not exists (select 1 from public.suppliers s
                                             where s.id = v_record and s.workspace_id = p_mine))
       or (p_kind <> 'supplier' and not exists (select 1 from public.billing_parties b
                                                 where b.member_id = v_record and b.workspace_id = p_mine)) then
      return jsonb_build_object('state', 'not_made', 'reason', 'unknown_record');
    end if;
  end if;
  if v_new and (exists (select 1 from public.party_links where workspace_id = p_mine and request_id = v_request)
                or exists (select 1 from public.billing_party_links where workspace_id = p_mine and request_id = v_request)) then
    return jsonb_build_object('state', 'not_made', 'reason', 'ended');
  end if;
  if v_new then
    v_card := public.business_card_of(p_other);
    if p_kind = 'supplier' and exists (
         select 1 from public.suppliers s
          where s.workspace_id = p_mine and s.tax_id_kind = 'vat' and s.tax_identifier <> ''
            and s.tax_identifier = public.supplier_tax_identifier(v_card ->> 'vat_id') ->> 'value') then
      return jsonb_build_object('state', 'not_made', 'reason', 'tax_id_taken');
    end if;
    -- the record and its link together, or neither
    begin
      if p_kind = 'supplier' then
        v_record := public.save_supplier(p_mine, null, v_card ->> 'legal_name', v_card ->> 'vat_id', 'vat',
          v_card ->> 'street', v_card ->> 'postal_code', v_card ->> 'city', v_card ->> 'country_code', '', '');
      else
        v_record := public.billing_customer_create_v1(p_mine, jsonb_build_object(
          'company', v_card ->> 'legal_name', 'street', v_card ->> 'street', 'postal_code', v_card ->> 'postal_code',
          'city', v_card ->> 'city', 'country_code', v_card ->> 'country_code', 'vat_id', v_card ->> 'vat_id',
          'legal_id', v_card ->> 'legal_id'));
      end if;
      v_link := public.business_link_mirror_put(p_kind, p_mine, p_other, v_record, p_me, p_asked_by, v_request);
    exception when others then
      -- a deadlock, a full disk or a stopped statement is no answer about the record
      if left(sqlstate, 2) in ('40', '53', '55', '57', '58', 'XX') then
        raise;
      end if;
      return jsonb_build_object('state', 'not_made', 'reason', case when sqlstate = 'DKN01' then 'right' else 'refused' end);
    end;
    return jsonb_build_object('state', 'made', 'link_id', v_link, 'record_id', v_record);
  end if;
  v_link := public.business_link_mirror_put(p_kind, p_mine, p_other, v_record, p_me, p_asked_by, v_request);
  if v_link is null then
    return jsonb_build_object('state', 'not_made', 'reason', 'ended');
  end if;
  return jsonb_build_object('state', 'linked', 'link_id', v_link, 'record_id', v_record);
end;
$fn$;
revoke execute on function public.business_link_mirror(text, uuid, uuid, uuid, uuid, uuid, text, boolean) from public, anon, authenticated;

-- What a decision may ask of the opposite direction: nothing, a new record, or the id of one; a refusal asks nothing.
create or replace function public.business_link_mirror_asked(p_accept boolean, p_mirror text)
returns text language plpgsql immutable set search_path = public as $fn$
declare
  v_mirror text := coalesce(p_mirror, 'none');
begin
  if v_mirror not in ('none', 'new')
     and v_mirror !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     or v_mirror <> 'none' and not p_accept then
    raise exception 'a confirmation names no record, a new one or one of its own' using errcode = 'DKU07';
  end if;
  return v_mirror;
end;
$fn$;
revoke execute on function public.business_link_mirror_asked(boolean, text) from public, anon, authenticated;

-- Two people, or the two businesses at once: whoever decides a link between these two waits for the other's decision.
create or replace function public.business_link_pair_lock(p_a uuid, p_b uuid)
returns void language sql security definer set search_path = public as $fn$
  select pg_advisory_xact_lock(hashtextextended('business-link:' || least(p_a, p_b) || greatest(p_a, p_b), 1353))
$fn$;
revoke execute on function public.business_link_pair_lock(uuid, uuid) from public, anon, authenticated;

drop function public.decide_billing_party_link_v1(uuid, boolean);
-- The business asked confirms or refuses that it is a customer of the asking one; with p_mirror the asking business
-- becomes its supplier in the same decision.
create function public.decide_billing_party_link_v1(p_link_id uuid, p_accept boolean, p_mirror text default 'none')
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  l public.billing_party_links;
  v_me uuid;
  v_mirror text;
  v_again boolean := false;
begin
  -- the business deciding is the link's, so the actor is checked against it below (is_admin_of answers false
  -- without a signed-in user); a delegated assistant session never decides
  if public.mcp_is_delegated() then
    raise exception 'only an admin of the business asked decides a link' using errcode = 'DKN01';
  end if;
  select * into l from public.billing_party_links where id = p_link_id;
  -- a link the caller may not decide is unknown to it: its existence is not told
  if l.id is null or not public.is_admin_of(l.target_workspace_id) then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  if p_accept is null then
    raise exception 'a decision confirms or refuses' using errcode = 'DKU07';
  end if;
  v_mirror := public.business_link_mirror_asked(p_accept, p_mirror);
  perform public.business_link_pair_lock(l.workspace_id, l.target_workspace_id);
  select * into l from public.billing_party_links where id = p_link_id for update;
  if l.id is null then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = l.target_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if l.state <> 'requested' then
    if not ((l.state = 'confirmed' and p_accept) or (l.state = 'refused' and not p_accept)) then
      raise exception 'already decided' using errcode = 'DKD01';
    end if;
    v_again := true;
  else
    update public.billing_party_links
       set state = case when p_accept then 'confirmed' else 'refused' end, decided_at = now()
     where id = l.id
    returning * into l;
    insert into public.billing_party_link_decisions (link_id, workspace_id, decided_by)
    values (l.id, l.target_workspace_id, v_me)
    on conflict (link_id) do update set decided_by = excluded.decided_by;
    perform public.business_link_tells_asker('billing_party_link_requested', l.id, l.workspace_id, l.requested_by, l.state);
  end if;
  return public.billing_party_link_answer(l, v_again) || jsonb_build_object('mirror', public.business_link_mirror(
    'supplier', l.id, l.target_workspace_id, l.workspace_id, v_me, l.requested_by, v_mirror, v_again));
end;
$fn$;
revoke execute on function public.decide_billing_party_link_v1(uuid, boolean, text) from public, anon;
grant execute on function public.decide_billing_party_link_v1(uuid, boolean, text) to authenticated;

drop function public.decide_party_link_v1(uuid, boolean);
-- The business asked confirms or refuses that it is a teacher or a supplier of the asking one; with p_mirror the asking
-- business becomes its billing customer in the same decision. A teacher's link has no opposite direction.
create function public.decide_party_link_v1(p_link_id uuid, p_accept boolean, p_mirror text default 'none')
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  l public.party_links;
  v_me uuid;
  v_mirror text;
  v_again boolean := false;
begin
  if public.mcp_is_delegated() then
    raise exception 'only an admin of the business asked decides a link' using errcode = 'DKN01';
  end if;
  select * into l from public.party_links where id = p_link_id;
  -- a link the caller may not decide is unknown to it: its existence is not told
  if l.id is null or not public.is_admin_of(l.target_workspace_id) then
    raise exception 'unknown link subject' using errcode = 'DKU04';
  end if;
  if p_accept is null then
    raise exception 'a decision confirms or refuses' using errcode = 'DKU07';
  end if;
  v_mirror := public.business_link_mirror_asked(p_accept, p_mirror);
  if v_mirror <> 'none' and l.subject_kind <> 'supplier' then
    raise exception 'only a supplier has an opposite: a customer' using errcode = 'DKU07';
  end if;
  perform public.business_link_pair_lock(l.workspace_id, l.target_workspace_id);
  select * into l from public.party_links where id = p_link_id for update;
  if l.id is null then
    raise exception 'unknown link subject' using errcode = 'DKU04';
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = l.target_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if l.state <> 'requested' then
    if not ((l.state = 'confirmed' and p_accept) or (l.state = 'refused' and not p_accept)) then
      raise exception 'already decided' using errcode = 'DKD01';
    end if;
    v_again := true;
  else
    update public.party_links
       set state = case when p_accept then 'confirmed' else 'refused' end, decided_at = now()
     where id = l.id
    returning * into l;
    insert into public.party_link_decisions (link_id, workspace_id, decided_by)
    values (l.id, l.target_workspace_id, v_me)
    on conflict (link_id) do update set decided_by = excluded.decided_by;
    perform public.business_link_tells_asker('party_link_requested', l.id, l.workspace_id, l.requested_by, l.state);
  end if;
  return public.party_link_answer(l, v_again) || jsonb_build_object('mirror', public.business_link_mirror(
    'customer', l.id, l.target_workspace_id, l.workspace_id, v_me, l.requested_by, v_mirror, v_again));
end;
$fn$;
revoke execute on function public.decide_party_link_v1(uuid, boolean, text) from public, anon;
grant execute on function public.decide_party_link_v1(uuid, boolean, text) to authenticated;

-- The record of this business that carries the asking business's tax number: a supplier or a billing customer, for whoever
-- manages those; null when there is none. It says which record, never the number.
create or replace function public.business_link_match(p_kind text, p_mine uuid, p_other uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_tax text := public.supplier_tax_identifier(public.business_card_of(p_other) ->> 'vat_id') ->> 'value';
begin
  if coalesce(v_tax, '') = '' then
    return null;
  end if;
  if p_kind = 'supplier' and public.has_permission(p_mine, 'managePurchases') then
    return (select jsonb_build_object('id', s.id, 'name', s.name) from public.suppliers s
             where s.workspace_id = p_mine and s.tax_identifier = v_tax order by s.tax_id_kind, s.id limit 1);
  elsif p_kind = 'customer' and public.has_permission(p_mine, 'manageBillingCustomers') then
    return (select jsonb_build_object('id', b.member_id, 'name', public.billing_party_display_name(b.member_id))
              from public.billing_parties b
             where b.workspace_id = p_mine and b.archived_at is null and b.vat_id <> ''
               and public.supplier_tax_identifier(b.vat_id) ->> 'value' = v_tax order by b.member_id limit 1);
  end if;
  return null;
end;
$fn$;
revoke execute on function public.business_link_match(text, uuid, uuid) from public, anon, authenticated;

-- The links asked of this business as a customer, each with its own supplier record that fits (match), if there is one.
create or replace function public.billing_party_links_asked_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated() or not public.is_admin_of(p_workspace_id) then
    raise exception 'only an admin of this business reads the links asked of it' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('link_id', l.id, 'seller', w.name,
                                        'customer', public.billing_party_display_name(l.member_id), 'state', l.state,
                                        'requested_at', l.requested_at, 'decided_at', l.decided_at, 'revoked_at', l.revoked_at)
                     || case when f.match is null then '{}'::jsonb else jsonb_build_object('match', f.match) end
                     order by l.requested_at desc, l.id)
      from public.billing_party_links l join public.workspaces w on w.id = l.workspace_id
      left join lateral (select public.business_link_match('supplier', p_workspace_id, l.workspace_id) as match
                          where l.state in ('requested', 'confirmed')) f on true
     where l.target_workspace_id = p_workspace_id), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.billing_party_links_asked_v1(uuid) from public, anon;
grant execute on function public.billing_party_links_asked_v1(uuid) to authenticated;

-- The links asked of this business as a teacher or a supplier; a supplier's with its own customer that fits (match).
create or replace function public.party_links_asked_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated() or not public.is_admin_of(p_workspace_id) then
    raise exception 'only an admin of this business reads the links asked of it' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('link_id', l.id, 'host', w.name, 'subject_kind', l.subject_kind,
                                        'subject', public.party_link_subject_name(l), 'state', l.state,
                                        'requested_at', l.requested_at, 'decided_at', l.decided_at, 'revoked_at', l.revoked_at)
                     || case when f.match is null then '{}'::jsonb else jsonb_build_object('match', f.match) end
                     order by l.requested_at desc, l.id)
      from public.party_links l join public.workspaces w on w.id = l.workspace_id
      left join lateral (select public.business_link_match('customer', p_workspace_id, l.workspace_id) as match
                          where l.subject_kind = 'supplier' and l.state in ('requested', 'confirmed')) f on true
     where l.target_workspace_id = p_workspace_id), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.party_links_asked_v1(uuid) from public, anon;
grant execute on function public.party_links_asked_v1(uuid) to authenticated;

-- The one way a private message is written, with every rule of it. p_known: the recipient already agreed to a relation
-- with the sender, so a first message from outside their reachability is no request; "nobody" stays nobody.
create or replace function public.account_message_put(
  p_recipient uuid, p_body text, p_expected_account uuid, p_known boolean)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare v_id uuid; v_a uuid; v_b uuid; v_state text := 'accepted';
begin
  if auth.uid() is null or p_expected_account is distinct from auth.uid() then raise exception 'account changed'; end if;
  if p_recipient is null or p_recipient = auth.uid() or p_body is null
     or length(btrim(p_body)) not between 1 and 4000 then raise exception 'invalid message'; end if;
  if public.account_blocked_between(auth.uid(), p_recipient) then
    raise exception 'recipient unavailable';
  end if;
  v_a := least(auth.uid(), p_recipient); v_b := greatest(auth.uid(), p_recipient);
  perform pg_advisory_xact_lock(hashtextextended(v_a::text || v_b::text, 1791));
  select id into v_id from public.account_conversations where user_a = v_a and user_b = v_b;
  if v_id is null then
    if not public.account_field_visible_to(p_recipient, 'reachability', auth.uid()) then
      -- outside my reachability is a REQUEST, unless I said "only me".
      if public.account_audience_of(p_recipient, 'reachability') = 'nobody' then
        raise exception 'recipient unavailable';
      end if;
      if not p_known then
        if (select count(*) from public.account_conversations c
             where c.requested_by = auth.uid() and c.request_state <> 'accepted'
               and c.created_datetime > now() - interval '1 day') >= (public.setting_value(null, 'messaging.message_requests_per_day') #>> '{}')::int then
          raise exception 'message limit reached';
        end if;
        v_state := 'pending';
      end if;
    end if;
    insert into public.account_conversations (user_a, user_b, request_state, requested_by)
    values (v_a, v_b, v_state, case when v_state = 'pending' then auth.uid() end)
    returning id into v_id;
  end if;
  if (select count(*) from public.account_messages
       where author_id = auth.uid() and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'message limit reached';
  end if;
  insert into public.account_messages (conversation_id, author_id, body) values (v_id, auth.uid(), btrim(p_body));
  update public.account_conversations set updated_at = now() where id = v_id;
  return v_id;
end;
$fn$;
revoke execute on function public.account_message_put(uuid, text, uuid, boolean) from public, anon, authenticated;

-- A private message to another account.
create or replace function public.send_account_message(p_recipient uuid, p_body text, p_expected_account uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
begin
  perform public.mcp_require_native();
  return public.account_message_put(p_recipient, p_body, p_expected_account, false);
end;
$fn$;
revoke execute on function public.send_account_message(uuid, text, uuid) from public, anon;
grant execute on function public.send_account_message(uuid, text, uuid) to authenticated;

-- A message to the person who asked for or confirmed this link in the other business, while they are active there: the
-- link is the agreement to be written to. Answers the conversation.
create or replace function public.open_linked_business_conversation_v1(p_link_id uuid, p_body text, p_expected_account uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_to uuid;
begin
  perform public.mcp_require_native();
  select m.user_id into v_to from public.business_link_in_use(p_link_id) u
    left join public.members m on m.id = u.decided_by and m.workspace_id = u.target_workspace_id and m.status = 'active';
  if v_to is null then
    raise exception 'recipient unavailable';
  end if;
  return public.account_message_put(v_to, p_body, p_expected_account, true);
end;
$fn$;
revoke execute on function public.open_linked_business_conversation_v1(uuid, text, uuid) from public, anon;
grant execute on function public.open_linked_business_conversation_v1(uuid, text, uuid) to authenticated;

-- What this business rents from those that hold it as a linked customer: of each booking in its name the place, the
-- times and the charge, and nothing else. A cancelled booking is none, and a charge taken back is no charge.
create or replace function public.linked_rentals_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null or public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'managePurchases') then
    raise exception 'only whoever manages the purchases reads what this business rents' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('link_id', l.id, 'business', w.name, 'rentals', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'place', coalesce(public.mcp_place_label(r.seat_id, r.desk_id, r.office_id, r.level_id),
                                        public.reservation_charge_place_day(c) ->> 'place', ''),
                      'from', r.starts_at, 'until', r.ends_at, 'charge_cents', c.amount_cents, 'currency', w.currency_code)
                      order by r.starts_at desc, r.id)
               from public.reservations r
               left join public.reservation_charges c on c.reservation_id = r.id and c.reversed_at is null
              where r.workspace_id = l.workspace_id and r.member_id = l.member_id and r.status <> 'cancelled'), '[]'::jsonb))
             order by w.name, l.id)
      from public.billing_party_links l join public.workspaces w on w.id = l.workspace_id
     where l.target_workspace_id = p_workspace_id and l.state = 'confirmed'), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.linked_rentals_v1(uuid) from public, anon;
grant execute on function public.linked_rentals_v1(uuid) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1353);
