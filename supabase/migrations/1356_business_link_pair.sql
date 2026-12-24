-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no table and no column; two functions take one more parameter with a default, so the call of an app of the last
--  release answers as before, with one more key; two lists carry one more key where there is something to say; four new
--  functions a person calls and nine the server keeps to itself; the sending of a message keeps every rule it had)
--
-- One decision links two businesses in both directions, and each can use the link.
--
--   * decide_billing_party_link_v1 and decide_party_link_v1 take p_mirror: 'none', 'new', or the id of a record of the
--     business that decides. With a record the opposite link is written in the same transaction: confirmed when
--     whoever asked is an admin of the asking business, for they agreed by asking, and else asked of its admins. 'new' makes the record from what the
--     other business prints on its invoices, through the function that saves such a record and with its rights. What was
--     not made is said in the answer, and the decision stands all the same.
--   * business_card_v1: what the linked business states about itself, while the link is confirmed.
--   * The business that asked is told the answer once, in the two notices that exist. The notice is ended when it is
--     written: nobody has to act on it.
--   * The lists of the links asked of a business name the record that carries the asking business's tax number.
--   * open_linked_business_conversation_v1: a message to the person who confirmed the link on the other side.
--   * linked_rentals_v1: what a business rents from those that hold it as a linked customer.
--   * link_new_record_by_code_v1: a new customer or supplier from the code of the other business, its link asked with it.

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
  p_type text, p_subject_kind text, p_link_id uuid, p_workspace_id uuid, p_asked_by uuid, p_state text)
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
          jsonb_build_object('answered_link', p_link_id, 'subject_kind', p_subject_kind, 'answer', p_state,
                             'ended', p_state, 'ended_at', now()), 'applied');
end;
$fn$;
revoke execute on function public.business_link_tells_asker(text, text, uuid, uuid, uuid, text) from public, anon, authenticated;

-- The links a business holds on its suppliers, or on its billing customers, in one shape.
create or replace function public.business_links_of(p_kind text, p_mine uuid)
returns table (link_id uuid, record_id uuid, target_id uuid, state text, request_id uuid, requested_at timestamptz,
               decided_at timestamptz, revoked_at timestamptz, revoked_by uuid)
language sql stable security definer set search_path = public as $fn$
  select l.id, l.supplier_id, l.target_workspace_id, l.state, l.request_id, l.requested_at, l.decided_at, l.revoked_at, l.revoked_by
    from public.party_links l where p_kind = 'supplier' and l.workspace_id = p_mine and l.subject_kind = 'supplier'
  union all
  select l.id, l.member_id, l.target_workspace_id, l.state, l.request_id, l.requested_at, l.decided_at, l.revoked_at, l.revoked_by
    from public.billing_party_links l where p_kind = 'customer' and l.workspace_id = p_mine
$fn$;
revoke execute on function public.business_links_of(text, uuid) from public, anon, authenticated;

-- Writes the opposite link of one record, or uses the one that waits. With p_confirm it stands at once and names who
-- asked as the one who agreed; without it an admin of the asking business is asked, as for every link.
create or replace function public.business_link_mirror_put(
  p_kind text, p_mine uuid, p_other uuid, p_record uuid, p_me uuid, p_asked_by uuid, p_request uuid, p_confirm boolean)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_id uuid;
begin
  select o.link_id into v_id from public.business_links_of(p_kind, p_mine) o
   where o.record_id = p_record and o.target_id = p_other and o.state = 'requested';
  if p_kind = 'supplier' then
    if v_id is null then
      insert into public.party_links (workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id,
                                      requested_by, decided_at)
      values (p_mine, 'supplier', p_record, p_other, case when p_confirm then 'confirmed' else 'requested' end, p_request,
              p_me, case when p_confirm then now() end)
      returning id into v_id;
    elsif p_confirm then
      update public.party_links set state = 'confirmed', decided_at = now() where id = v_id;
    end if;
    if p_confirm then
      insert into public.party_link_decisions (link_id, workspace_id, decided_by) values (v_id, p_other, p_asked_by)
      on conflict (link_id) do update set decided_by = excluded.decided_by;
    end if;
  else
    if v_id is null then
      insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, state, request_id,
                                              requested_by, decided_at)
      values (p_mine, p_record, p_other, case when p_confirm then 'confirmed' else 'requested' end, p_request,
              p_me, case when p_confirm then now() end)
      returning id into v_id;
    elsif p_confirm then
      update public.billing_party_links set state = 'confirmed', decided_at = now() where id = v_id;
    end if;
    if p_confirm then
      insert into public.billing_party_link_decisions (link_id, workspace_id, decided_by) values (v_id, p_other, p_asked_by)
      on conflict (link_id) do update set decided_by = excluded.decided_by;
    end if;
  end if;
  return v_id;
end;
$fn$;
revoke execute on function public.business_link_mirror_put(text, uuid, uuid, uuid, uuid, uuid, uuid, boolean) from public, anon, authenticated;

-- The opposite direction of a confirmed link, as the business that decided it (p_mine) wants it: what was made, linked or
-- asked, or why nothing was. p_kind is what the other business becomes here: a supplier or a customer. It never refuses:
-- the decision it belongs to stands. p_again: that decision was already taken before.
create or replace function public.business_link_mirror(
  p_kind text, p_link_id uuid, p_mine uuid, p_other uuid, p_me uuid, p_asked_by uuid, p_asked_at timestamptz,
  p_mirror text, p_again boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_request uuid := md5('business-link-mirror:' || p_link_id)::uuid;
  v_card jsonb;
  v_record uuid;
  v_state text;
  v_link uuid;
  v_new boolean := false;
  v_confirm boolean;
begin
  if p_mirror = 'none' then
    return jsonb_build_object('state', 'none');
  end if;
  if not public.has_permission(p_mine, case p_kind when 'supplier' then 'managePurchases' else 'manageBillingCustomers' end) then
    return jsonb_build_object('state', 'not_made', 'reason', 'right');
  end if;
  -- whoever ends one of these links now waits, so what is read below stays true
  if p_kind = 'supplier' then
    perform 1 from public.party_links where workspace_id = p_mine and target_workspace_id = p_other for update;
  else
    perform 1 from public.billing_party_links where workspace_id = p_mine and target_workspace_id = p_other for update;
  end if;
  -- the two businesses may already be linked this way: the same decision again, and a new record, make no second one
  select o.record_id, o.state into v_record, v_state from public.business_links_of(p_kind, p_mine) o
   where o.target_id = p_other and o.state in ('requested', 'confirmed') order by o.state, o.requested_at, o.link_id limit 1;
  if p_mirror = 'new' then
    v_new := v_record is null;
  elsif not (p_again and v_state is not distinct from 'confirmed') then
    v_record := p_mirror::uuid;
    if (p_kind = 'supplier' and not exists (select 1 from public.suppliers s
                                             where s.id = v_record and s.workspace_id = p_mine))
       or (p_kind <> 'supplier' and not exists (select 1 from public.billing_parties b
                                                 where b.member_id = v_record and b.workspace_id = p_mine)) then
      return jsonb_build_object('state', 'not_made', 'reason', 'unknown_record');
    end if;
  end if;
  select o.link_id into v_link from public.business_links_of(p_kind, p_mine) o
   where o.record_id = v_record and o.target_id = p_other and o.state = 'confirmed';
  if v_link is not null then
    return jsonb_build_object('state', 'linked', 'link_id', v_link, 'record_id', v_record);
  end if;
  -- the agreement of the asking business counts while it was not taken back: it refused or ended such a link after it
  -- asked (an end that names nobody of this business is the other one's). An opposite this link once made is not made twice.
  if exists (select 1 from public.business_links_of(p_kind, p_mine) o
              where o.target_id = p_other
                and (o.state = 'refused' and o.decided_at > p_asked_at
                     or o.state = 'revoked' and o.revoked_by is null and o.revoked_at > p_asked_at
                     or o.request_id = v_request and o.state in ('refused', 'revoked'))) then
    return jsonb_build_object('state', 'not_made', 'reason', 'ended');
  end if;
  if exists (select 1 from public.business_links_of(p_kind, p_mine) o
              where o.record_id = v_record and o.target_id <> p_other and o.state in ('requested', 'confirmed')) then
    return jsonb_build_object('state', 'not_made', 'reason', 'linked_elsewhere');
  end if;
  if v_new then
    v_card := public.business_card_of(p_other);
    if p_kind = 'supplier' and exists (
         select 1 from public.suppliers s
          where s.workspace_id = p_mine and s.tax_id_kind = 'vat' and s.tax_identifier <> ''
            and s.tax_identifier = public.supplier_tax_identifier(v_card ->> 'vat_id') ->> 'value') then
      return jsonb_build_object('state', 'not_made', 'reason', 'tax_id_taken');
    end if;
  end if;
  -- only an admin confirms a link: the person who asked agrees for the asking business when they are one now
  v_confirm := exists (select 1 from public.members m
                        where m.id = p_asked_by and m.workspace_id = p_other and m.status = 'active' and (m.is_admin or m.is_owner));
  -- the record and its link together, or neither
  begin
    if v_new and p_kind = 'supplier' then
      v_record := public.save_supplier(p_mine, null, v_card ->> 'legal_name', v_card ->> 'vat_id', 'vat',
        v_card ->> 'street', v_card ->> 'postal_code', v_card ->> 'city', v_card ->> 'country_code', '', '');
    elsif v_new then
      v_record := public.billing_customer_create_v1(p_mine, jsonb_build_object(
        'company', v_card ->> 'legal_name', 'street', v_card ->> 'street', 'postal_code', v_card ->> 'postal_code',
        'city', v_card ->> 'city', 'country_code', v_card ->> 'country_code', 'vat_id', v_card ->> 'vat_id',
        'legal_id', v_card ->> 'legal_id'));
    end if;
    v_link := public.business_link_mirror_put(p_kind, p_mine, p_other, v_record, p_me, p_asked_by, v_request, v_confirm);
  -- what the record's own rules refuse; any other error is no answer about the record and stops the decision
  exception when raise_exception or integrity_constraint_violation or data_exception or insufficient_privilege
              or sqlstate 'DKN01' or sqlstate 'DKM01' or sqlstate 'DKU01' or sqlstate 'DKU02' or sqlstate 'DKU03'
              or sqlstate 'DKU09' then
    return jsonb_build_object('state', 'not_made', 'reason', case when sqlstate = 'DKN01' then 'right' else 'refused' end);
  end;
  -- made after the decision was told: the asking business hears of this link too
  if p_again and v_confirm then
    perform public.business_link_tells_asker(
      case p_kind when 'supplier' then 'party_link_requested' else 'billing_party_link_requested' end,
      'opposite', v_link, p_other, p_asked_by, 'confirmed');
  end if;
  return jsonb_build_object('state', case when not v_confirm then 'asked' when v_new then 'made' else 'linked' end,
                            'link_id', v_link, 'record_id', v_record);
end;
$fn$;
revoke execute on function public.business_link_mirror(text, uuid, uuid, uuid, uuid, uuid, timestamptz, text, boolean)
  from public, anon, authenticated;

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
    perform public.business_link_tells_asker('billing_party_link_requested', 'customer', l.id, l.workspace_id, l.requested_by, l.state);
  end if;
  return public.billing_party_link_answer(l, v_again) || jsonb_build_object('mirror', public.business_link_mirror(
    'supplier', l.id, l.target_workspace_id, l.workspace_id, v_me, l.requested_by, l.requested_at, v_mirror, v_again));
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
    perform public.business_link_tells_asker('party_link_requested', l.subject_kind, l.id, l.workspace_id, l.requested_by, l.state);
  end if;
  return public.party_link_answer(l, v_again) || jsonb_build_object('mirror', public.business_link_mirror(
    'customer', l.id, l.target_workspace_id, l.workspace_id, v_me, l.requested_by, l.requested_at, v_mirror, v_again));
end;
$fn$;
revoke execute on function public.decide_party_link_v1(uuid, boolean, text) from public, anon;
grant execute on function public.decide_party_link_v1(uuid, boolean, text) to authenticated;

-- The record of this business that carries the same tax number as the asking business: a supplier or a billing customer,
-- for whoever manages those; null when there is none, or when that record is already linked to another business. The tax
-- number is only what the other side says of itself, and nobody has checked it: so the record's name and the name the
-- asking business states are given side by side, for a person to compare. The number itself is not given.
create or replace function public.business_link_match(p_kind text, p_mine uuid, p_other uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_card jsonb := public.business_card_of(p_other);
  v_tax text := public.supplier_tax_identifier(v_card ->> 'vat_id') ->> 'value';
begin
  if coalesce(v_tax, '') = '' or not public.has_permission(p_mine,
       case p_kind when 'supplier' then 'managePurchases' else 'manageBillingCustomers' end) then
    return null;
  end if;
  return (
    select jsonb_build_object('id', r.id, 'name', r.name, 'business', v_card ->> 'legal_name')
      from (select s.id, s.name from public.suppliers s
             where p_kind = 'supplier' and s.workspace_id = p_mine and s.tax_identifier = v_tax
            union all
            select b.member_id, public.billing_party_display_name(b.member_id) from public.billing_parties b
             where p_kind = 'customer' and b.workspace_id = p_mine and b.archived_at is null and b.vat_id <> ''
               and public.supplier_tax_identifier(b.vat_id) ->> 'value' = v_tax) r
     where not exists (select 1 from public.business_links_of(p_kind, p_mine) o
                        where o.record_id = r.id and o.target_id <> p_other and o.state in ('requested', 'confirmed'))
     order by r.id limit 1);
end;
$fn$;
revoke execute on function public.business_link_match(text, uuid, uuid) from public, anon, authenticated;

-- The links asked of this business as a customer, each with its own supplier record that fits (match), if there is one.
-- restates 1048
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
-- restates 1108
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

-- A message to the person who asked for or confirmed this link in the other business, while they are active there: the
-- link is the agreement to be written to. Answers the conversation. Every rule of a private message is the one of
-- send_account_message; only the first message is no request, and "nobody" stays nobody.
create or replace function public.open_linked_business_conversation_v1(p_link_id uuid, p_body text, p_expected_account uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid := auth.uid();
  v_to uuid;
  v_a uuid;
  v_b uuid;
begin
  perform public.mcp_require_native();
  select m.user_id into v_to from public.business_link_in_use(p_link_id) u
    left join public.members m on m.id = u.decided_by and m.workspace_id = u.target_workspace_id and m.status = 'active';
  if v_to is null then
    raise exception 'nobody of the linked business to write to' using errcode = 'DKU04';
  end if;
  if v_to <> v_me and public.account_audience_of(v_to, 'reachability') is distinct from 'nobody' then
    -- an accepted conversation that stands already is what makes the message no request; a refusal below undoes it
    v_a := least(v_me, v_to);
    v_b := greatest(v_me, v_to);
    perform pg_advisory_xact_lock(hashtextextended(v_a::text || v_b::text, 1791));
    insert into public.account_conversations (user_a, user_b, request_state) values (v_a, v_b, 'accepted')
    on conflict (user_a, user_b) do nothing;
  end if;
  return public.send_account_message(v_to, p_body, p_expected_account);
end;
$fn$;
revoke execute on function public.open_linked_business_conversation_v1(uuid, text, uuid) from public, anon;
grant execute on function public.open_linked_business_conversation_v1(uuid, text, uuid) to authenticated;

-- What this business rents from those that hold it as a linked customer: of each booking in its name the place, the
-- times and the charge, and nothing else. A cancelled booking is none, and a charge taken back is no charge.
create or replace function public.linked_rentals_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.command_actor(p_workspace_id, 'managePurchases', null,
    'only whoever manages the purchases reads what this business rents');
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

-- A new customer or supplier from the code another business gave: a record with the name that business prints and nothing
-- else, made by the function that saves such a record, and its link asked by the function that asks every link. That
-- function judges the code and the request id; what it refuses undoes the record. A business that is already linked this
-- way, or asked, is answered with the record it has, and the code stays unused.
create or replace function public.link_new_record_by_code_v1(p_workspace_id uuid, p_kind text, p_code text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_other uuid;
  v_record uuid;
  v_name text;
  v_answer jsonb;
begin
  -- before anything else is looked at, so that nobody without the right learns whether a code works
  perform public.command_actor(p_workspace_id, case p_kind when 'supplier' then 'managePurchases' else 'manageBillingCustomers' end,
    null, 'only someone who manages the customers or the suppliers makes one from a code');
  if p_kind is null or p_kind not in ('customer', 'supplier') then
    raise exception 'a code makes a customer or a supplier' using errcode = 'DKU07';
  end if;
  if p_request_id is null then
    raise exception 'a link request names its request id' using errcode = 'DKU07';
  end if;
  -- a second session with this code waits here, and then reads what the first one made
  select c.workspace_id into v_other from public.billing_party_link_codes c
   where c.code_hash = public.billing_party_link_code_hash(p_code) for update;
  select o.record_id into v_record from public.business_links_of(p_kind, p_workspace_id) o where o.request_id = p_request_id;
  if v_record is null then
    if v_other is null then
      raise exception 'a customer or supplier is linked to another business that exists' using errcode = 'DKU06';
    end if;
    -- two codes of one business at the same time make one record
    perform public.business_link_pair_lock(p_workspace_id, v_other);
    select o.record_id into v_record from public.business_links_of(p_kind, p_workspace_id) o
     where o.target_id = v_other and o.state in ('requested', 'confirmed') order by o.state, o.requested_at, o.link_id limit 1;
  end if;
  if v_record is null then
    v_name := public.business_card_of(v_other) ->> 'legal_name';
    if p_kind = 'supplier' then
      v_record := public.save_supplier(p_workspace_id, null, v_name, '', 'vat', '', '', '', '', '', '');
    else
      v_record := public.billing_customer_create_v1(p_workspace_id, jsonb_build_object('company', v_name));
    end if;
  end if;
  if p_kind = 'supplier' then
    v_answer := public.request_party_link_v1(p_workspace_id, 'supplier', v_record, p_code, p_request_id);
    select s.name into v_name from public.suppliers s where s.id = v_record;
  else
    v_answer := public.request_billing_party_link_by_code_v1(p_workspace_id, v_record, p_code, p_request_id);
    v_name := public.billing_party_display_name(v_record);
  end if;
  return jsonb_build_object('record_id', v_record, 'link_id', v_answer -> 'link_id', 'state', v_answer -> 'state',
                            'name', v_name, 'replayed', v_answer -> 'replayed');
end;
$fn$;
revoke execute on function public.link_new_record_by_code_v1(uuid, text, text, uuid) from public, anon;
grant execute on function public.link_new_record_by_code_v1(uuid, text, text, uuid) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1356);
