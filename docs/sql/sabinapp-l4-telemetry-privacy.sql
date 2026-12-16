BEGIN;
CREATE OR REPLACE FUNCTION public.get_my_business_metrics(p_business_id uuid)
RETURNS TABLE(business_id uuid, total_views bigint, total_contact_clicks bigint)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
 SELECT b.id,
 (SELECT count(*) FROM public.page_views v WHERE v.business_id=b.id),
 (SELECT count(*) FROM public.contact_clicks c WHERE c.business_id=b.id)
 FROM public.businesses b
 WHERE b.id=p_business_id AND auth.uid() IS NOT NULL
 AND public.is_current_user_adult()
 AND public.is_profile_complete(auth.uid())
 AND (public.is_business_owner(b.id) OR public.has_permission('admin.review_businesses'))
$function$;
REVOKE ALL ON FUNCTION public.get_my_business_metrics(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_my_business_metrics(uuid) TO authenticated, service_role;
REVOKE ALL PRIVILEGES ON TABLE public.page_views, public.contact_clicks, public.search_logs FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON TABLE public.coupon_redemptions FROM PUBLIC, anon, authenticated;
GRANT SELECT (id,coupon_id,user_id,redeemed_at,notes) ON public.coupon_redemptions TO authenticated;
ALTER POLICY coupon_redemptions_select_self_owner_or_admin ON public.coupon_redemptions TO authenticated USING (user_id=auth.uid() AND public.is_profile_complete(auth.uid()));
DO $verify$
DECLARE r text; t text;
BEGIN
 FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
  FOREACH t IN ARRAY ARRAY['public.page_views','public.contact_clicks','public.search_logs'] LOOP
   IF has_table_privilege(r,t,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') OR has_any_column_privilege(r,t,'SELECT,INSERT,UPDATE,REFERENCES') THEN RAISE EXCEPTION 'Residual telemetry access: % %',r,t; END IF;
  END LOOP;
 END LOOP;
END $verify$;
NOTIFY pgrst,'reload schema';
COMMIT;
