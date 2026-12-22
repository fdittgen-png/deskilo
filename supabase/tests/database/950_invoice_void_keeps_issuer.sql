-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- An issued invoice keeps the site and the company it was issued by, also in the
-- three changes it still allows: the void, the settlement link and its removal.
-- The guard compares old and new without the system columns, and the issuing site
-- and company are two of those, so each allowed change is tried here alone and
-- together with another site or company. No client may write an invoice at all:
-- the callers that matter are the server's own roles, which no policy restrains.
begin;
select plan(17);

do $seed$
declare
  u uuid := gen_random_uuid();
  ws uuid; ws_other uuid; m uuid; site_a uuid; site_b uuid; v_open uuid; v_bill uuid; v_plain uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  values (u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'issuer-' || u || '@deskilo.test', '', now(), now(), now());
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Issuer kept', 'FR', 'EUR', 'Europe/Paris', u) returning id into ws;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Another company', 'FR', 'EUR', 'Europe/Paris', u) returning id into ws_other;
  insert into public.members (workspace_id, user_id, is_owner, is_admin)
  values (ws, u, true, true) returning id into m;
  select id into site_a from public.sites where workspace_id = ws and is_default;
  if site_a is null then
    insert into public.sites (workspace_id, name, country_code, is_default)
    values (ws, 'Site A', 'FR', true) returning id into site_a;
  end if;
  insert into public.sites (workspace_id, name, country_code, sort_order)
  values (ws, 'Site B', 'FR', 1) returning id into site_b;
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature, site_id)
  values (ws, m, m, 'K-1', 'Kept', '[]'::jsonb, 1000, 'EUR', 'K', 'Issuer kept', 'K', 'sig', site_a) returning id into v_open;
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature, site_id)
  values (ws, m, m, 'K-2', 'Settling', '[]'::jsonb, 1000, 'EUR', 'K', 'Issuer kept', 'K', 'sig', site_a) returning id into v_bill;
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature, site_id)
  values (ws, m, m, 'K-3', 'Settled', '[]'::jsonb, 1000, 'EUR', 'K', 'Issuer kept', 'K', 'sig', site_a) returning id into v_plain;
  update public.invoices set settled_by_invoice_id = v_bill where id = v_plain;
  perform set_config('t.open', v_open::text, true);
  perform set_config('t.settling', v_bill::text, true);
  perform set_config('t.settled', v_plain::text, true);
  perform set_config('t.site_a', site_a::text, true);
  perform set_config('t.site_b', site_b::text, true);
  perform set_config('t.company_b', ws_other::text, true);
end;
$seed$;

-- One update of one invoice as one server role, always undone: what the row then
-- says (its site, whether void, whether settled), or the refusal.
create function pg_temp.try(p_role text, p_invoice text, p_set text) returns text language plpgsql as $$
declare
  v_out text; v_rows bigint;
begin
  begin
    execute format('set local role %I', p_role);
    execute format('update public.invoices set %s where id = %L', p_set, current_setting('t.' || p_invoice));
    get diagnostics v_rows = row_count;
    reset role;
    select v_rows || case when i.site_id = current_setting('t.site_a')::uuid then ' same site' else ' other site' end
           || case when i.voided_at is null then '' else ', void' end
           || case when i.settled_by_invoice_id is null then '' else ', settled' end
      into v_out from public.invoices i where i.id = current_setting('t.' || p_invoice)::uuid;
    raise exception using errcode = 'P0B35', message = 'undo the update';
  exception
    when sqlstate 'P0B35' then null;
    when others then v_out := sqlstate || ' ' || sqlerrm;
  end;
  return v_out;
end;
$$;

create function pg_temp.void_with(p_more text) returns text language sql as $$
  select 'voided_at = now(), voided_by_name = ''K''' || p_more $$;
create function pg_temp.settle_with(p_more text) returns text language sql as $$
  select format('settled_by_invoice_id = %L', current_setting('t.settling')) || p_more $$;
create function pg_temp.unsettle_with(p_more text) returns text language sql as $$
  select 'settled_by_invoice_id = null' || p_more $$;
create function pg_temp.other_site() returns text language sql as $$
  select format(', site_id = %L', current_setting('t.site_b')) $$;
create function pg_temp.other_company() returns text language sql as $$
  select format(', company_id = %L', current_setting('t.company_b')) $$;

-- the changes an issued invoice allows, alone
select is(pg_temp.try('service_role', 'open', pg_temp.void_with('')), '1 same site, void', 'an issued invoice is voided');
select is(pg_temp.try('service_role', 'open', pg_temp.settle_with('')), '1 same site, settled', 'an issued invoice is settled by another');
select is(pg_temp.try('service_role', 'settled', pg_temp.unsettle_with('')), '1 same site', 'and the settlement is taken back');
select is(pg_temp.try('service_role', 'open', pg_temp.void_with(format(', site_id = %L', current_setting('t.site_a')))),
  '1 same site, void', 'a void that writes the same site again goes through');

-- the same changes with another issuing site or company in the statement
select is(pg_temp.try('service_role', 'open', pg_temp.void_with(pg_temp.other_site())),
  'DKI04 invoices are immutable', 'a void does not move the invoice to another site');
select is(pg_temp.try('service_role', 'open', pg_temp.void_with(', site_id = null')),
  'DKI04 invoices are immutable', 'nor take its site away');
select is(pg_temp.try('service_role', 'open', pg_temp.void_with(pg_temp.other_company())),
  'DKI04 invoices are immutable', 'nor name another company');
select is(pg_temp.try('service_role', 'open', pg_temp.settle_with(pg_temp.other_site())),
  'DKI04 invoices are immutable', 'a settlement does not move the invoice to another site');
select is(pg_temp.try('service_role', 'open', pg_temp.settle_with(pg_temp.other_company())),
  'DKI04 invoices are immutable', 'nor name another company');
select is(pg_temp.try('service_role', 'settled', pg_temp.unsettle_with(pg_temp.other_site())),
  'DKI04 invoices are immutable', 'taking a settlement back does not move the invoice to another site');
select is(pg_temp.try('service_role', 'settled', pg_temp.unsettle_with(pg_temp.other_company())),
  'DKI04 invoices are immutable', 'nor name another company');

-- the role the functions of the server run as
select is(pg_temp.try('postgres', 'open', pg_temp.void_with('')), '1 same site, void', 'the owner of the tables voids an invoice too');
select is(pg_temp.try('postgres', 'open', pg_temp.void_with(pg_temp.other_site())),
  'DKI04 invoices are immutable', 'and is held to the same site by a void');
select is(pg_temp.try('postgres', 'open', pg_temp.settle_with(pg_temp.other_site())),
  'DKI04 invoices are immutable', 'by a settlement');
select is(pg_temp.try('postgres', 'settled', pg_temp.unsettle_with(pg_temp.other_site())),
  'DKI04 invoices are immutable', 'and by its removal');

-- nothing else became possible
select is(pg_temp.try('service_role', 'open', format('site_id = %L', current_setting('t.site_b'))),
  'DKI04 invoices are immutable', 'the site alone does not change once it is set');
select is(pg_temp.try('service_role', 'open', pg_temp.void_with(', total_cents = 1')),
  'DKI04 invoices are immutable', 'and a void changes no amount');

select * from finish();
rollback;
