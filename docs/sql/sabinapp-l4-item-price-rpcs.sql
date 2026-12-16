BEGIN;
CREATE OR REPLACE FUNCTION public.get_public_business_item_prices(p_item_ids uuid[])
RETURNS TABLE(id uuid, price numeric)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
  SELECT i.id, CASE WHEN i.show_price IS TRUE THEN i.price ELSE NULL::numeric END
  FROM public.business_items i
  WHERE cardinality(p_item_ids) BETWEEN 1 AND 1000
    AND i.id = ANY(p_item_ids)
    AND i.is_active IS TRUE
    AND public.is_public_business_eligible(i.business_id)
$function$;

CREATE OR REPLACE FUNCTION public.get_private_business_item_prices(p_item_ids uuid[])
RETURNS TABLE(id uuid, price numeric)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
  SELECT i.id, i.price
  FROM public.business_items i
  WHERE cardinality(p_item_ids) BETWEEN 1 AND 1000
    AND i.id = ANY(p_item_ids)
    AND auth.uid() IS NOT NULL
    AND public.is_current_user_adult()
    AND public.is_profile_complete(auth.uid())
    AND (public.is_business_owner(i.business_id)
         OR public.has_permission('admin.review_businesses'))
$function$;

REVOKE ALL ON FUNCTION public.get_public_business_item_prices(uuid[]), public.get_private_business_item_prices(uuid[]) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_public_business_item_prices(uuid[]) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_private_business_item_prices(uuid[]) TO authenticated, service_role;
NOTIFY pgrst, 'reload schema';
COMMIT;
