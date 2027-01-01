-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A business that charges no VAT has answered the step "VAT" of the setup guide.
--
--   * The step is done when a rate is in force today, or when the business does not charge VAT and somebody confirmed that.
--     A place in VAT nobody confirmed stays open, and so does a business with VAT whose rates are all switched off or over.
--   * A business is declared real by its owner, an active co-owner included. Back to a test takes it who configures it.

-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

do $patch$
declare v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.workspace_setup_status(uuid)'::regprocedure),
    $o$    'vat', exists (select 1 from public.vat_rates where workspace_id = p_workspace_id),$o$,
    $n$    -- a rate in force, or the confirmed answer that the business charges no VAT
    'vat', exists (select 1 from public.vat_rates r where r.workspace_id = p_workspace_id and r.active
                      and r.valid_from <= public.workspace_today(p_workspace_id)
                      and (r.valid_to is null or r.valid_to > public.workspace_today(p_workspace_id)))
           or (w.vat_regime <> 'vat_registered' and w.vat_regime_confirmed_at is not null),$n$);
  if v_def is null then raise exception 'workspace_setup_status is not the function this was written for' using errcode = 'P0001'; end if;
  execute v_def;
end $patch$;

do $patch$
declare v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.set_workspace_environment(uuid, text)'::regprocedure),
    $o$  update public.workspaces set environment = p_environment$o$,
    $n$  -- the mark of a test protects who reads a paper of this business
  if p_environment = 'prod' and not public.is_owner_of(p_workspace_id) then
    raise exception 'only an owner declares a business real' using errcode = 'DKN01';
  end if;
  update public.workspaces set environment = p_environment$n$);
  if v_def is null then raise exception 'set_workspace_environment is not the function this was written for' using errcode = 'P0001'; end if;
  execute v_def;
end $patch$;

select public.set_deskilo_schema_version(1578);
