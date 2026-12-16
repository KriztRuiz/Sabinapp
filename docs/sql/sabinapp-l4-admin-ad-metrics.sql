BEGIN;
CREATE OR REPLACE FUNCTION public.get_admin_ad_metrics(p_campaign_ids uuid[])
RETURNS TABLE(campaign_id uuid,total_impressions bigint,total_clicks bigint)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
 SELECT c.id,
 (SELECT count(*) FROM public.ad_impressions i WHERE i.campaign_id=c.id),
 (SELECT count(*) FROM public.ad_clicks a WHERE a.campaign_id=c.id)
 FROM public.ad_campaigns c
 WHERE cardinality(p_campaign_ids) BETWEEN 1 AND 100
 AND c.id=ANY(p_campaign_ids)
 AND auth.uid() IS NOT NULL
 AND public.is_current_user_adult()
 AND public.is_profile_complete(auth.uid())
 AND public.has_permission('admin.manage_ads')
$function$;
REVOKE ALL ON FUNCTION public.get_admin_ad_metrics(uuid[]) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_admin_ad_metrics(uuid[]) TO authenticated, service_role;
NOTIFY pgrst,'reload schema';
COMMIT;
