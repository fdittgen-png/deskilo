-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (four nullable columns on session_entitlements; two commands; one trigger on the invoice matches; no row changes)
--
-- #3633 (v3, studio S4.B1) -- selling and granting what pays for a session.
--   * session_entitlement_sell_v1: whoever issues invoices sells a session product to a person -- one standalone invoice
--     of #4165 (its draft and its issue in one transaction), one line: the product's name, quantity 1 (one pass; its
--     sessions are not the commercial quantity), its price as charged (gross), the service of its same-seller catalogue
--     mapping and that service's VAT rate when it has one. The entitlement keeps the invoice and the line's commercial
--     line_id: two purchases of the same product are two sales, two lines. Asked again with the same request, the same
--     invoice and entitlement.
--   * Activation: sold `settled` (the default), the entitlement is pending until the invoice is settled -- its match
--     (invoice_matches) is confirmed and pays its total, or its remainder was written off by a validated decision. An issued invoice, a
--     declared payment or a match waiting for its validator activates nothing; the validity starts on the business's day
--     of activation. A settlement undone (the match removed, back to pending, lowered) puts an unused sale back to pending;
--     a used one keeps its uses. Sold `on credit`, it is active at once, the invoice open
--     as visible debt, with who decided and why (the right to manage billing beside issuing).
--   * session_entitlement_grant_v1: whoever manages the services grants a product for free -- active at once, no invoice
--     (a free grant makes no zero invoice), with who granted and why.
-- Refusals: DKO07 a sale or a grant refused (the detail names why); DKN01 a right is missing or the feature is off; the
-- standalone invoice's own (DKI01) pass through.

-- ── where a sold entitlement came from, and the request that made it ─────────────────────────────────────
-- audience: all row readers (as readable as the entitlement they belong to)
alter table public.session_entitlements
  add column if not exists source_invoice_id uuid,
  add column if not exists request_id uuid,
  add column if not exists credit_by_member_id uuid,
  add column if not exists credit_reason text check (char_length(credit_reason) <= 200);
alter table public.session_entitlements
  add constraint session_entitlements_source_invoice_fk foreign key (workspace_id, source_invoice_id)
    references public.invoices (workspace_id, id),
  add constraint session_entitlements_credit_by_fk foreign key (workspace_id, credit_by_member_id)
    references public.members (workspace_id, id),
  add constraint session_entitlements_sold check ((source_kind = 'sale') = (source_invoice_id is not null)),
  add constraint session_entitlements_credit check (credit_by_member_id is null or source_kind = 'sale');
create unique index session_entitlements_one_per_request on public.session_entitlements (workspace_id, request_id)
  where request_id is not null;
create index session_entitlements_by_invoice on public.session_entitlements (source_invoice_id) where state = 'pending';

-- ── the product, as a sale or a grant holds it ────────────────────────────────────────────────────────
create or replace function public.session_entitlement_snapshot(p_product public.session_entitlement_products)
returns jsonb language sql immutable set search_path = public as $fn$
  select jsonb_build_object('kind', p_product.kind, 'name', p_product.name, 'sessions', p_product.sessions,
    'quota_period', p_product.quota_period, 'quota', p_product.quota, 'validity_days', p_product.validity_days,
    'category_ids', to_jsonb(p_product.category_ids), 'revision', p_product.revision)
$fn$;
revoke execute on function public.session_entitlement_snapshot(public.session_entitlement_products) from public, anon, authenticated;

-- the product an active sale or grant may hold, locked; refused otherwise
create or replace function public.session_entitlement_product_for_sale(p_workspace_id uuid, p_product_id uuid, p_holder uuid)
returns public.session_entitlement_products language plpgsql volatile set search_path = public as $fn$
declare
  v_p public.session_entitlement_products;
begin
  if not public.feature_effective(p_workspace_id, 'sessionPasses') then
    perform public.refuse('DKN01', null, 'the session passes are off');
  end if;
  select * into v_p from public.session_entitlement_products p where p.workspace_id = p_workspace_id and p.id = p_product_id;
  if v_p.id is null or not v_p.active then
    perform public.refuse('DKO07', '{"reason": "product_unknown"}'::jsonb, 'no such product on sale');
  end if;
  if not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_holder) then
    perform public.refuse('DKO07', '{"reason": "holder_unknown"}'::jsonb, 'no such person in this business');
  end if;
  return v_p;
end;
$fn$;
revoke execute on function public.session_entitlement_product_for_sale(uuid, uuid, uuid) from public, anon, authenticated;

-- ── the sale ──────────────────────────────────────────────────────────────────────────────────────────
create or replace function public.session_entitlement_sell_v1(p_workspace_id uuid, p_request_id uuid, p_holder uuid,
                                                              p_product_id uuid, p_policy text, p_reason text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_e public.session_entitlements;
  v_p public.session_entitlement_products;
  v_policy text := coalesce(nullif(p_policy, ''), 'settled');
  v_me uuid;
  v_today date;
  v_digits int;
  v_line jsonb;
  v_draft jsonb;
  v_invoice uuid;
  v_line_id uuid;
begin
  if char_length(btrim(coalesce(p_reason, ''))) > 200 then
    perform public.refuse('DKO07', '{"reason": "reason_too_long"}'::jsonb, 'a reason is at most 200 characters');
  end if;
  if p_request_id is null or v_policy not in ('settled', 'credit') then
    perform public.refuse('DKO07', '{"reason": "sale_shape"}'::jsonb, 'a sale names its request and its policy');
  end if;
  select * into v_e from public.session_entitlements e where e.workspace_id = p_workspace_id and e.request_id = p_request_id;
  if v_e.id is not null then
    return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', v_e.source_invoice_id, 'state', v_e.state, 'replayed', true);
  end if;
  v_p := public.session_entitlement_product_for_sale(p_workspace_id, p_product_id, p_holder);
  if v_p.currency is distinct from (select w.currency_code from public.workspaces w where w.id = p_workspace_id) then
    perform public.refuse('DKO07', '{"reason": "currency"}'::jsonb, 'a product is sold in the business''s currency');
  end if;
  if v_policy = 'credit' then
    if not public.has_permission(p_workspace_id, 'manageBilling') then
      perform public.refuse('DKN01', null, 'a sale on credit is decided by whoever manages the billing');
    end if;
    if btrim(coalesce(p_reason, '')) = '' then
      perform public.refuse('DKO07', '{"reason": "credit_reason"}'::jsonb, 'a sale on credit says why');
    end if;
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  v_today := public.workspace_today(p_workspace_id);
  v_digits := public.currency_minor_digits(v_p.currency);
  -- one pass: quantity 1 at its price as charged; the service of its catalogue mapping, and that service's VAT rate
  v_line := jsonb_strip_nulls(jsonb_build_object(
    'description', v_p.name, 'quantity', '1',
    'unit_price', trim_scale(v_p.price_minor::numeric / power(10::numeric, v_digits))::text,
    'basis', 'gross', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
    'service_id', v_p.catalogue_item_id,
    'vat_rate_id', (select s.vat_rate_id from public.services s
                     where s.workspace_id = p_workspace_id and s.id = v_p.catalogue_item_id)));
  v_draft := public.save_standalone_invoice_draft_v1(p_workspace_id, null, null, p_holder, v_today, v_today, '', '',
                                                     jsonb_build_array(v_line));
  v_invoice := (public.issue_standalone_invoice_v1(p_workspace_id, (v_draft ->> 'draft_id')::uuid,
                                                   (v_draft ->> 'revision')::int, p_request_id) ->> 'invoice_id')::uuid;
  select (i.lines -> 0 -> 'commercial' ->> 'line_id')::uuid into v_line_id from public.invoices i where i.id = v_invoice;
  insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                           state, source_kind, source_line_id, source_invoice_id, request_id,
                                           credit_by_member_id, credit_reason)
  values (p_workspace_id, p_holder, v_p.id, public.session_entitlement_snapshot(v_p), v_p.sessions, v_today,
          v_today + v_p.validity_days - 1, case when v_policy = 'credit' then 'active' else 'pending' end, 'sale', v_line_id,
          v_invoice, p_request_id, case when v_policy = 'credit' then v_me end,
          case when v_policy = 'credit' then btrim(p_reason) end)
  returning * into v_e;
  return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', v_invoice, 'state', v_e.state, 'replayed', false);
end;
$fn$;
revoke execute on function public.session_entitlement_sell_v1(uuid, uuid, uuid, uuid, text, text) from public, anon;
grant execute on function public.session_entitlement_sell_v1(uuid, uuid, uuid, uuid, text, text) to authenticated;

-- ── the grant ─────────────────────────────────────────────────────────────────────────────────────────
create or replace function public.session_entitlement_grant_v1(p_workspace_id uuid, p_request_id uuid, p_holder uuid,
                                                               p_product_id uuid, p_reason text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_e public.session_entitlements;
  v_p public.session_entitlement_products;
  v_me uuid;
  v_today date;
begin
  if not public.has_permission(p_workspace_id, 'manageServices') then
    perform public.refuse('DKN01', null, 'a session product is granted by whoever manages the services');
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) > 200 then
    perform public.refuse('DKO07', '{"reason": "reason_too_long"}'::jsonb, 'a reason is at most 200 characters');
  end if;
  if p_request_id is null or btrim(coalesce(p_reason, '')) = '' then
    perform public.refuse('DKO07', '{"reason": "grant_reason"}'::jsonb, 'a grant names its request and says why');
  end if;
  select * into v_e from public.session_entitlements e where e.workspace_id = p_workspace_id and e.request_id = p_request_id;
  if v_e.id is not null then
    return jsonb_build_object('entitlement_id', v_e.id, 'state', v_e.state, 'replayed', true);
  end if;
  v_p := public.session_entitlement_product_for_sale(p_workspace_id, p_product_id, p_holder);
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  v_today := public.workspace_today(p_workspace_id);
  insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                           state, source_kind, granted_by_member_id, grant_reason, request_id)
  values (p_workspace_id, p_holder, v_p.id, public.session_entitlement_snapshot(v_p), v_p.sessions, v_today,
          v_today + v_p.validity_days - 1, 'active', 'grant', v_me, btrim(p_reason), p_request_id)
  returning * into v_e;
  return jsonb_build_object('entitlement_id', v_e.id, 'state', v_e.state, 'replayed', false);
end;
$fn$;
revoke execute on function public.session_entitlement_grant_v1(uuid, uuid, uuid, uuid, text) from public, anon;
grant execute on function public.session_entitlement_grant_v1(uuid, uuid, uuid, uuid, text) to authenticated;

-- ── activation on settlement, and back to pending when it is undone ───────────────────────────────────
-- An invoice is settled when its match is confirmed and pays its total, or its remainder was written off by a validated
-- decision (writeoff_at; a partial payment alone leaves it open, 0100) (invoice_matches: one per invoice; a match waiting for its validator is `pending` and proves nothing -- nor do the
-- payment parts it reserves meanwhile). Settled, a pending sale through it is active, valid from the business's day.
-- No longer settled (the match undone, set back to pending, or lowered), a sale through it that nothing has used yet is
-- pending again; one already used keeps its uses (a delivered session is never undone), and one sold on credit stays
-- as it was decided. Only while the feature is on: a match is never refused because of it.
create or replace function public.session_entitlements_follow_settlement(p_workspace_id uuid, p_invoice_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_today date;
begin
  if p_invoice_id is null
     or not exists (select 1 from public.session_entitlements e where e.source_invoice_id = p_invoice_id)
     or not public.feature_effective(p_workspace_id, 'sessionPasses') then
    return;
  end if;
  if exists (select 1 from public.invoice_matches m join public.invoices i on i.id = m.invoice_id
              where m.invoice_id = p_invoice_id and m.status = 'confirmed'
                and (m.paid_cents >= i.total_cents or m.writeoff_at is not null)) then
    v_today := public.workspace_today(p_workspace_id);
    update public.session_entitlements e
       set state = 'active', valid_from = v_today,
           valid_until = v_today + (e.product ->> 'validity_days')::int - 1, revision = e.revision + 1
     where e.source_invoice_id = p_invoice_id and e.state = 'pending';
  else
    update public.session_entitlements e
       set state = 'pending', revision = e.revision + 1
     where e.source_invoice_id = p_invoice_id and e.state = 'active' and e.credit_by_member_id is null
       and not exists (select 1 from public.session_entitlement_uses u where u.entitlement_id = e.id and u.state = 'used');
  end if;
end;
$fn$;
revoke execute on function public.session_entitlements_follow_settlement(uuid, uuid) from public, anon, authenticated;

create or replace function public.session_entitlements_on_settlement()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if tg_op in ('UPDATE', 'DELETE') then
    perform public.session_entitlements_follow_settlement(old.workspace_id, old.invoice_id);
  end if;
  if tg_op in ('INSERT', 'UPDATE') and (tg_op = 'INSERT' or new.invoice_id is distinct from old.invoice_id
                                        or new.status is distinct from old.status or new.paid_cents is distinct from old.paid_cents
                                        or new.writeoff_at is distinct from old.writeoff_at) then
    perform public.session_entitlements_follow_settlement(new.workspace_id, new.invoice_id);
  end if;
  return null;
end;
$fn$;
revoke execute on function public.session_entitlements_on_settlement() from public, anon, authenticated;
create trigger session_entitlements_on_settlement after insert or update or delete on public.invoice_matches
  for each row execute function public.session_entitlements_on_settlement();

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1075);
