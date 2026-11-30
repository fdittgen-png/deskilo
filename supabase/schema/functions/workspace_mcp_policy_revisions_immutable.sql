CREATE OR REPLACE FUNCTION public.workspace_mcp_policy_revisions_immutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  raise exception 'a policy revision is history: it is never rewritten';
end;
$function$
