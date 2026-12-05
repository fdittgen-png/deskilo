-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table; seven new functions; the commands of the last release keep their signatures and bodies)
--
-- #4674 -- twice is once. The same request sent twice at the same moment (a second press, a retry whose first
-- answer was lost) acted twice in four commands and lost a change in a fifth. Now:
--   * command_request: one row per request a person's app sends to one of these commands, keyed by the business and
--     the request id the app drew for the action (the shape of reservation_requests, 0214, and session_requests,
--     1078): the command, a digest of what it asked, and once done the answer it got.
--   * sell_credit_once, buy_package_once, submit_expense_once, distribute_expense_once: the command of the same name,
--     unchanged, run once per request id. The first caller claims the id; a second caller with the same id waits for
--     the first to finish, then gets the first answer (replayed) and nothing happens again. The same id with another
--     command or other arguments is refused (DKG30) and nothing happens.
--   * set_billing_rules_v2: saves the billing rules only over the rules the person read. The stored rules already hold
--     what is saved: unchanged (a save retried after its answer was lost). A rule someone changed meanwhile: the save is
--     refused (DK409, as the workspace settings, 0241) and nothing is written. The save is merged into the stored
--     rules, so the rules this form does not edit are kept.
-- Who may: each command asks what its legacy command asks; the requests are read by whoever holds workspaceSettings.
-- Refusals: DKG30 a request id that holds another request; DK409 the billing rules changed since they were read.

create table public.command_request (
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  request_id uuid not null,
  command text not null check (command in ('sell_credit', 'buy_package', 'submit_expense', 'distribute_expense')),
  digest text not null,
  outcome jsonb,
  primary key (workspace_id, request_id)
);
select public.ensure_system_columns('command_request');
select public.ensure_table_guards('public.command_request', array['workspaceSettings']);

-- The answer a request already has (with "replayed"), or null to go on. The first caller's row holds the second
-- caller at the insert until the first commits; the same id with another command or digest is refused.
create or replace function public.command_request_begin(p_workspace_id uuid, p_request_id uuid, p_command text, p_digest text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_r public.command_request;
begin
  if p_request_id is null then
    perform public.refuse('DKG11', '{"field": "request_id", "reason": "missing"}'::jsonb, 'a request id is required');
  end if;
  insert into public.command_request (workspace_id, request_id, command, digest)
  values (p_workspace_id, p_request_id, p_command, p_digest)
  on conflict (workspace_id, request_id) do nothing;
  select * into v_r from public.command_request r
   where r.workspace_id = p_workspace_id and r.request_id = p_request_id for update;
  if v_r.command <> p_command or v_r.digest <> p_digest then
    perform public.refuse('DKG30', null, 'this request id already holds another request');
  end if;
  return v_r.outcome || case when v_r.outcome is null then null else '{"replayed": true}'::jsonb end;
end;
$fn$;
revoke execute on function public.command_request_begin(uuid, uuid, text, text) from public, anon, authenticated;

-- The answer a request got, kept for its repeats.
create or replace function public.command_request_end(p_workspace_id uuid, p_request_id uuid, p_outcome jsonb)
returns jsonb language sql volatile security definer set search_path = public as $fn$
  update public.command_request set outcome = p_outcome
   where workspace_id = p_workspace_id and request_id = p_request_id
  returning outcome
$fn$;
revoke execute on function public.command_request_end(uuid, uuid, jsonb) from public, anon, authenticated;

-- ── G1: a carnet sold once ─────────────────────────────────────────────────────────────────────────────────────────
create or replace function public.sell_credit_once(p_workspace_id uuid, p_member_id uuid, p_product_id uuid, p_request_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
begin
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'sell_credit',
    md5(jsonb_build_array(p_member_id, p_product_id)::text));
  if v_done is not null then return v_done; end if;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('id', public.sell_credit(p_workspace_id, p_member_id, p_product_id)));
end;
$fn$;
revoke execute on function public.sell_credit_once(uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.sell_credit_once(uuid, uuid, uuid, uuid) to authenticated;

-- ── G2: a package bought once ───────────────────────────────────────────────────────────────────────────────────────
create or replace function public.buy_package_once(p_workspace_id uuid, p_package_id uuid, p_request_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
begin
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'buy_package',
    md5(jsonb_build_array(auth.uid(), p_package_id)::text));
  if v_done is not null then return v_done; end if;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('id', public.buy_package(p_workspace_id, p_package_id)));
end;
$fn$;
revoke execute on function public.buy_package_once(uuid, uuid, uuid) from public, anon;
grant execute on function public.buy_package_once(uuid, uuid, uuid) to authenticated;

-- ── G3: an expense submitted once ──────────────────────────────────────────────────────────────────────────────────
create or replace function public.submit_expense_once(
  p_workspace_id uuid, p_amount_cents integer, p_category text, p_request_id uuid,
  p_description text default '', p_supply jsonb default null, p_vat jsonb default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
begin
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'submit_expense',
    md5(jsonb_build_array(auth.uid(), p_amount_cents, p_category, p_description, p_supply, p_vat)::text));
  if v_done is not null then return v_done; end if;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('id', public.submit_expense(p_workspace_id, p_amount_cents, p_category, p_description, p_supply, p_vat)));
end;
$fn$;
revoke execute on function public.submit_expense_once(uuid, integer, text, uuid, text, jsonb, jsonb) from public, anon;
grant execute on function public.submit_expense_once(uuid, integer, text, uuid, text, jsonb, jsonb) to authenticated;

-- ── G4: an expense distributed once ────────────────────────────────────────────────────────────────────────────────
create or replace function public.distribute_expense_once(
  p_workspace_id uuid, p_title text, p_amount_cents integer, p_method text, p_period text, p_shares jsonb,
  p_request_id uuid, p_source_event_id uuid default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
begin
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'distribute_expense',
    md5(jsonb_build_array(auth.uid(), p_title, p_amount_cents, p_method, p_period, p_shares, p_source_event_id)::text));
  if v_done is not null then return v_done; end if;
  return public.command_request_end(p_workspace_id, p_request_id, jsonb_build_object('id',
    public.distribute_expense(p_workspace_id, p_title, p_amount_cents, p_method, p_period, p_shares, p_source_event_id)));
end;
$fn$;
revoke execute on function public.distribute_expense_once(uuid, text, integer, text, text, jsonb, uuid, uuid) from public, anon;
grant execute on function public.distribute_expense_once(uuid, text, integer, text, text, jsonb, uuid, uuid) to authenticated;

-- ── G5: the billing rules saved over what was read ─────────────────────────────────────────────────────────────────
-- p_expected holds the rules the form read, p_rules what it saves (the same keys). A key someone stored with another
-- value since is a conflict (DK409); a key nobody stored was read as its default and is no conflict. The save is MERGED
-- into the stored rules: the keys the form does not edit (the repartition, a new member's defaults) are kept.
create or replace function public.set_billing_rules_v2(p_workspace_id uuid, p_expected jsonb, p_rules jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_stored jsonb;
  v_key text;
begin
  if not (public.has_permission(p_workspace_id, 'workspaceSettings') or public.has_permission(p_workspace_id, 'manageBilling')) then
    perform public.refuse('DKN01', null, 'not allowed to change the workspace settings');
  end if;
  select coalesce(billing_rules, '{}'::jsonb) into v_stored from public.workspaces where id = p_workspace_id for update;
  if not found then
    perform public.refuse('DKN01', null, 'not allowed to change the workspace settings');
  end if;
  if not exists (select 1 from jsonb_each(coalesce(p_rules, '{}'::jsonb)) r
                  where v_stored -> r.key is distinct from r.value) then
    return jsonb_build_object('status', 'unchanged', 'rules', v_stored);
  end if;
  for v_key in select jsonb_object_keys(coalesce(p_expected, '{}'::jsonb)) loop
    if v_stored ? v_key and v_stored -> v_key is distinct from p_expected -> v_key then
      -- DK409 is raised as 0241 raises it: refuse() takes the lettered codes only
      raise exception using errcode = 'DK409', message = 'the billing rules changed since they were read',
        detail = jsonb_build_object('key', v_key)::text;
    end if;
  end loop;
  perform public.set_billing_rules(p_workspace_id, v_stored || coalesce(p_rules, '{}'::jsonb));
  return jsonb_build_object('status', 'saved',
    'rules', (select coalesce(billing_rules, '{}'::jsonb) from public.workspaces where id = p_workspace_id));
end;
$fn$;
revoke execute on function public.set_billing_rules_v2(uuid, jsonb, jsonb) from public, anon;
grant execute on function public.set_billing_rules_v2(uuid, jsonb, jsonb) to authenticated;

-- ── the export writes the requests whole, to whoever holds workspaceSettings ──
-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('command_request', 'workspaceSettings');
-- END EXPORT TABLE ROWS

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1087);
