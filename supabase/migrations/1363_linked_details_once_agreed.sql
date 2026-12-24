-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no table, no column and no parameter; the answers keep their shape)
--
-- The details of a linked business are filled in once it has agreed.
--
--   * A new customer or supplier made with a decision carries the other business's details when its admin asked for the
--     link, which is its agreement. Asked by somebody else, the record carries the name, and its link waits for an admin
--     there. Once confirmed, the record's page offers the details (business_card_v1).
--   * The own record with the same tax number is proposed under the same condition.

-- Whether the person who asked for a link agrees for the asking business: an active admin or owner of it now.
create or replace function public.business_link_asker_agrees(p_asked_by uuid, p_business uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.members m
                  where m.id = p_asked_by and m.workspace_id = p_business and m.status = 'active' and (m.is_admin or m.is_owner))
$fn$;
revoke execute on function public.business_link_asker_agrees(uuid, uuid) from public, anon, authenticated;

-- The opposite direction of a confirmed link, as the business that decided it (p_mine) wants it: what was made, linked or
-- asked, or why nothing was. It never refuses: the decision it belongs to stands.
-- restates 1357: 8 of 101 lines change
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
  -- only an admin confirms a link: the person who asked agrees for the asking business when they are one now
  v_confirm := public.business_link_asker_agrees(p_asked_by, p_other);
  if v_new then
    v_card := public.business_card_of(p_other);
    -- a business that has not agreed yet is a name, as in link_new_record_by_code_v1
    if not v_confirm then
      v_card := jsonb_build_object('legal_name', v_card ->> 'legal_name', 'street', '', 'postal_code', '', 'city', '',
                                   'country_code', '', 'vat_id', '', 'legal_id', '');
    end if;
    if p_kind = 'supplier' and v_confirm and exists (
         select 1 from public.suppliers s
          where s.workspace_id = p_mine and s.tax_id_kind = 'vat' and s.tax_identifier <> ''
            and s.tax_identifier = public.supplier_tax_identifier(v_card ->> 'vat_id') ->> 'value') then
      return jsonb_build_object('state', 'not_made', 'reason', 'tax_id_taken');
    end if;
  end if;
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

-- The links asked of this business as a customer, each with its own supplier record that fits (match), if there is one.
-- restates 1357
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
                          where l.state in ('requested', 'confirmed')
                            and public.business_link_asker_agrees(l.requested_by, l.workspace_id)) f on true
     where l.target_workspace_id = p_workspace_id), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.billing_party_links_asked_v1(uuid) from public, anon;
grant execute on function public.billing_party_links_asked_v1(uuid) to authenticated;

-- The links asked of this business as a teacher or a supplier; a supplier's with its own customer that fits (match).
-- restates 1357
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
                          where l.subject_kind = 'supplier' and l.state in ('requested', 'confirmed')
                            and public.business_link_asker_agrees(l.requested_by, l.workspace_id)) f on true
     where l.target_workspace_id = p_workspace_id), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.party_links_asked_v1(uuid) from public, anon;
grant execute on function public.party_links_asked_v1(uuid) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1363);
