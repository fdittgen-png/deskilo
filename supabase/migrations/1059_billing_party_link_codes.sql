-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table; four new functions; one export table row; nothing stored changes)
--
-- #4565 -- a business gives a supplier a link code instead of its business id. An admin of the business makes a short
-- code; the supplier's seller asks for the link with it (1048's request, the business named by the code). The code names
-- no business before it is used, is used once, expires and can be revoked.
--
--   * `billing_party_link_codes`: one row per code of the business that made it -- who made it and when, when it
--     expires, when it was revoked and by whom, when it was used and for which link. The code itself is never stored:
--     only its sha-256, so the business's own rows and its export cannot give it again; it is shown once, to whoever
--     made it. Read under the table guards of the business (whoever manages its members, as 1048's decisions).
--   * `make_billing_party_link_code_v1(ws, request id)`: an admin of the business, never an assistant; ten characters
--     of Crockford's base-32 (no I, L, O or U), shown as two groups of five. A replay by request id answers the same
--     row, without the code (it was shown once). A code lives 14 days: long enough to reach a supplier by mail, short
--     enough that a code nobody used stops opening a request. A fixed security term, not a business value (#4420).
--   * `revoke_billing_party_link_code_v1(code id)`: an admin of the business; a revoked or used code answers as it is.
--   * `request_billing_party_link_by_code_v1(ws, customer, code, request id)`: 1048's request, the business asked being
--     the code's. An unknown, revoked, used or expired code -- or the seller's own -- is refused in the words of an
--     unknown business id (DKU06): a code never tells whether it existed. Spaces and dashes are ignored, letters are
--     read in either case, and the letters base-32 leaves out read as the digits they look like (I and L as 1, O as 0).
--     A replay by request id answers the same link. A live link of the customer to that business is the answer, and the
--     code stays unused. 1049's notice is raised by the link's insert, as for a request by id.
--   * `request_billing_party_link_v1` (by id) stays for the apps that still ask with an id.
--   * export: the codes are an export table of the business that made them; erasure goes with the business.

create table public.billing_party_link_codes (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  code_hash text not null unique,
  request_id uuid not null,
  created_by uuid,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  revoked_at timestamptz,
  revoked_by uuid,
  used_at timestamptz,
  link_id uuid references public.billing_party_links(id) on delete set null,
  foreign key (workspace_id, created_by) references public.members(workspace_id, id) on delete set null (created_by),
  foreign key (workspace_id, revoked_by) references public.members(workspace_id, id) on delete set null (revoked_by),
  check ((revoked_by is null) or (revoked_at is not null)),
  check ((link_id is null) or (used_at is not null)),
  unique (workspace_id, request_id)
);
select public.ensure_system_columns('billing_party_link_codes');
select public.ensure_table_guards('public.billing_party_link_codes', array['manageMembers']);

-- a typed code as it is hashed: no spaces or dashes, upper case, I and L read as 1, O as 0
create or replace function public.billing_party_link_code_hash(p_code text)
returns text language sql immutable set search_path = public as $fn$
  select encode(extensions.digest(translate(upper(regexp_replace(coalesce(p_code, ''), '[\s-]', '', 'g')), 'ILO', '110'),
                                  'sha256'), 'hex')
$fn$;
revoke execute on function public.billing_party_link_code_hash(text) from public, anon, authenticated;

-- the answer of every code command: the code as its business reads it (the code itself only when just made)
create or replace function public.billing_party_link_code_answer(c public.billing_party_link_codes, p_code text,
                                                                 p_replayed boolean)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('code_id', c.id, 'code', p_code, 'created_at', c.created_at, 'expires_at', c.expires_at,
                            'revoked_at', c.revoked_at, 'used_at', c.used_at, 'replayed', p_replayed)
$fn$;
revoke execute on function public.billing_party_link_code_answer(public.billing_party_link_codes, text, boolean)
  from public, anon, authenticated;

-- an admin of the business makes a code to give a supplier
create or replace function public.make_billing_party_link_code_v1(p_workspace_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  c public.billing_party_link_codes;
  v_me uuid;
  v_alphabet constant text := '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  v_bytes bytea;
  v_code text;
begin
  if public.mcp_is_delegated() or not public.is_admin_of(p_workspace_id) then
    raise exception 'only an admin of this business makes a link code' using errcode = 'DKN01';
  end if;
  if p_request_id is null then
    raise exception 'a link code names its request id' using errcode = 'DKU07';
  end if;
  select * into c from public.billing_party_link_codes where workspace_id = p_workspace_id and request_id = p_request_id;
  if c.id is not null then
    return public.billing_party_link_code_answer(c, null, true);
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  loop
    v_bytes := extensions.gen_random_bytes(10);
    v_code := '';
    for i in 0..9 loop
      v_code := v_code || substr(v_alphabet, (get_byte(v_bytes, i) % 32) + 1, 1);
    end loop;
    exit when not exists (select 1 from public.billing_party_link_codes
                           where code_hash = public.billing_party_link_code_hash(v_code));
  end loop;
  insert into public.billing_party_link_codes (workspace_id, code_hash, request_id, created_by, expires_at)
  values (p_workspace_id, public.billing_party_link_code_hash(v_code), p_request_id, v_me, now() + make_interval(days => 14))
  returning * into c;
  return public.billing_party_link_code_answer(c, substr(v_code, 1, 5) || '-' || substr(v_code, 6, 5), false);
end;
$fn$;
revoke execute on function public.make_billing_party_link_code_v1(uuid, uuid) from public, anon;
grant execute on function public.make_billing_party_link_code_v1(uuid, uuid) to authenticated;

-- an admin of the business revokes a code it made; a code already revoked or used answers as it is
create or replace function public.revoke_billing_party_link_code_v1(p_code_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  c public.billing_party_link_codes;
  v_me uuid;
begin
  if public.mcp_is_delegated() then
    raise exception 'only an admin of this business revokes a link code' using errcode = 'DKN01';
  end if;
  select * into c from public.billing_party_link_codes where id = p_code_id for update;
  -- a code the caller may not revoke is unknown to it
  if c.id is null or not public.is_admin_of(c.workspace_id) then
    raise exception 'unknown link code' using errcode = 'DKU04';
  end if;
  if c.revoked_at is not null or c.used_at is not null then
    return public.billing_party_link_code_answer(c, null, true);
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = c.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  update public.billing_party_link_codes set revoked_at = now(), revoked_by = v_me where id = c.id
  returning * into c;
  return public.billing_party_link_code_answer(c, null, false);
end;
$fn$;
revoke execute on function public.revoke_billing_party_link_code_v1(uuid) from public, anon;
grant execute on function public.revoke_billing_party_link_code_v1(uuid) to authenticated;

-- the seller asks to link one of its billing customers to the business that gave it the code
create or replace function public.request_billing_party_link_by_code_v1(
  p_workspace_id uuid, p_member_id uuid, p_code text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  l public.billing_party_links;
  c public.billing_party_link_codes;
  v_me uuid;
  v_hash text := public.billing_party_link_code_hash(p_code);
begin
  v_me := public.command_actor(p_workspace_id, 'manageBillingCustomers', null,
                               'only someone who manages the billing customers asks for a link');
  if p_request_id is null then
    raise exception 'a link request names its request id' using errcode = 'DKU07';
  end if;
  -- a replay: the link this request made, asked with this code
  select * into l from public.billing_party_links where workspace_id = p_workspace_id and request_id = p_request_id;
  if l.id is not null then
    if l.member_id <> p_member_id or not exists (
         select 1 from public.billing_party_link_codes k where k.link_id = l.id and k.code_hash = v_hash) then
      raise exception 'this request id was used for another link' using errcode = 'DKU07';
    end if;
    return public.billing_party_link_answer(l, true);
  end if;
  if not exists (select 1 from public.billing_parties b where b.member_id = p_member_id and b.workspace_id = p_workspace_id) then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  select * into c from public.billing_party_link_codes where code_hash = v_hash for update;
  if c.id is null or c.revoked_at is not null or c.used_at is not null or c.expires_at <= now()
     or c.workspace_id = p_workspace_id then
    raise exception 'a billing customer is linked to another business that exists' using errcode = 'DKU06';
  end if;
  -- a live link of this customer to this business is the answer: asked twice, it is asked once
  select * into l from public.billing_party_links
   where member_id = p_member_id and target_workspace_id = c.workspace_id and state in ('requested', 'confirmed');
  if l.id is not null then
    return public.billing_party_link_answer(l, true);
  end if;
  insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, request_id, requested_by)
  values (p_workspace_id, p_member_id, c.workspace_id, p_request_id, v_me)
  returning * into l;
  update public.billing_party_link_codes set used_at = now(), link_id = l.id where id = c.id;
  return public.billing_party_link_answer(l, false);
end;
$fn$;
revoke execute on function public.request_billing_party_link_by_code_v1(uuid, uuid, text, uuid) from public, anon;
grant execute on function public.request_billing_party_link_by_code_v1(uuid, uuid, text, uuid) to authenticated;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('billing_party_link_codes', null);
-- END EXPORT TABLE ROWS

select public.set_deskilo_schema_version(1059);
