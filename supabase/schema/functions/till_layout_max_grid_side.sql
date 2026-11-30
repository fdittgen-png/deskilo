CREATE OR REPLACE FUNCTION public.till_layout_max_grid_side()
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$ select 24 $function$
