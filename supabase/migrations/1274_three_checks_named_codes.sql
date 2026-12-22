-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three functions patched: their signatures, their answers and who may call them are unchanged)
--
-- Three checks answer with the code of the rule they stand for.
--   * An online payment names whose invoices it pays. Without a subject it is refused as not the caller's own (DKC02),
--     before anything else about the payment is judged.
--   * The roles of an invitation are set by the active member who created it: who asks is judged first (DKN01).
--   * A session entitlement row that would change its business, or is written while the session passes are off, was
--     refused with a missing right on a helper function. The refusal now carries its own code (DKO03, DKN01).
-- What an app of the last release does after the change: the same as before; it always names the subject.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- whose payment it is, also when nobody is named
do $patch$
declare
  v_def text := pg_get_functiondef('public.open_standalone_payment_intent_v1(uuid, uuid, text, integer, text, uuid, uuid[])'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  if p_financial_subject_id is distinct from v_me.id and not public.has_permission(p_workspace_id, 'issueInvoices')$o$, $n$  -- a payment without a subject is nobody's own: two empty values are not the same person
  if (p_financial_subject_id is null or p_financial_subject_id is distinct from v_me.id)
     and not public.has_permission(p_workspace_id, 'issueInvoices')$n$);
  if v_def is null then raise exception '1274: an anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

-- an active member, asked before the invitation is looked at
do $patch$
declare
  v_def text := pg_get_functiondef('public.set_invitation_roles(uuid, text, text[])'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
     and m.status = 'active';
$o$, $n$$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  select * into v_inv from public.invitations
   where workspace_id = p_workspace_id and code = upper(btrim(p_code));
$o$, $n$  -- Who asks comes first: an active member of the business. The sentence is the one below, so the answer does not say
  -- whether the invitation exists.
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
     and m.status = 'active';
  if v_me is null then
    raise exception 'only the person who created an invitation sets its roles' using errcode = 'DKN01';
  end if;
  select * into v_inv from public.invitations
   where workspace_id = p_workspace_id and code = upper(btrim(p_code));
$n$);
  if v_def is null then raise exception '1274: an anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

-- the guard raises its own refusals: it runs with the writer's rights, who may not call the helper
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_entitlement_rules()'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$    perform public.refuse('DKO03', '{"reason": "business_fixed"}'::jsonb, 'a session entitlement row stays with its business');$o$, $n$    -- Raised here and not by public.refuse: this guard runs with the rights of whoever writes the row.
    raise exception 'a session entitlement row stays with its business' using errcode = 'DKO03', detail = '{"reason": "business_fixed"}';$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$    perform public.refuse('DKN01', null, 'the session passes are off');$o$, $n$    raise exception 'the session passes are off' using errcode = 'DKN01';$n$);
  if v_def is null then raise exception '1274: an anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

select public.set_deskilo_schema_version(1274);
