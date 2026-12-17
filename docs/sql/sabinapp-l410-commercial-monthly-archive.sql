BEGIN;
-- Private monthly commercial aggregates. No new collection or automatic purge.
CREATE TABLE sabinapp_metrics.commercial_monthly_archive (
 month_start date NOT NULL CHECK (extract(day FROM month_start)=1),
 business_id uuid,
 event_kind text NOT NULL CHECK (event_kind IN ('business_view','contact_click','search')),
 event_count bigint NOT NULL CHECK (event_count>0),
 CHECK ((event_kind='search')=(business_id IS NULL)),
 UNIQUE NULLS NOT DISTINCT (month_start,business_id,event_kind)
);
ALTER TABLE sabinapp_metrics.commercial_monthly_archive ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON sabinapp_metrics.commercial_monthly_archive FROM PUBLIC,anon,authenticated,service_role;
CREATE INDEX commercial_monthly_archive_business_idx ON sabinapp_metrics.commercial_monthly_archive(business_id,event_kind,month_start);

CREATE VIEW sabinapp_metrics.commercial_monthly_counts WITH (security_invoker=true) AS
 SELECT month_start,business_id,event_kind,sum(event_count)::bigint AS event_count
 FROM (
 SELECT date_trunc('month',v.created_at AT TIME ZONE 'America/Monterrey')::date AS month_start,v.business_id,'business_view'::text AS event_kind,count(*) AS event_count FROM public.page_views v GROUP BY 1,2
 UNION ALL
 SELECT date_trunc('month',c.created_at AT TIME ZONE 'America/Monterrey')::date,c.business_id,'contact_click',count(*) FROM public.contact_clicks c GROUP BY 1,2
 UNION ALL
 SELECT date_trunc('month',s.created_at AT TIME ZONE 'America/Monterrey')::date,NULL::uuid,'search',count(*) FROM public.search_logs s GROUP BY 1
 UNION ALL
 SELECT month_start,business_id,event_kind,event_count FROM sabinapp_metrics.commercial_monthly_archive
 ) q GROUP BY 1,2,3;
CREATE VIEW sabinapp_metrics.ad_monthly_counts WITH (security_invoker=true) AS
 SELECT month_start,campaign_id,asset_id,event_kind,sum(event_count)::bigint AS event_count
 FROM (
 SELECT date_trunc('month',i.shown_at AT TIME ZONE 'America/Monterrey')::date AS month_start,i.campaign_id,i.asset_id,i.impression_kind AS event_kind,count(*) AS event_count FROM public.ad_impressions i GROUP BY 1,2,3,4
 UNION ALL
 SELECT date_trunc('month',c.clicked_at AT TIME ZONE 'America/Monterrey')::date,c.campaign_id,c.asset_id,'click',count(*) FROM public.ad_clicks c GROUP BY 1,2,3
 UNION ALL
 SELECT month_start,campaign_id,asset_id,event_kind,event_count FROM sabinapp_metrics.ad_monthly_archive
 ) q GROUP BY 1,2,3,4;
CREATE VIEW sabinapp_metrics.platform_monthly_counts WITH (security_invoker=true) AS
 SELECT month_start,event_kind,sum(event_count)::bigint AS event_count FROM sabinapp_metrics.commercial_monthly_counts GROUP BY 1,2
 UNION ALL
 SELECT month_start,'ad_'||event_kind,sum(event_count)::bigint FROM sabinapp_metrics.ad_monthly_counts GROUP BY 1,2;
REVOKE ALL ON sabinapp_metrics.commercial_monthly_counts,sabinapp_metrics.ad_monthly_counts,sabinapp_metrics.platform_monthly_counts FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.get_my_business_metrics(p_business_id uuid)
RETURNS TABLE(business_id uuid,total_views bigint,total_contact_clicks bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO pg_catalog,public,pg_temp AS $function$
 SELECT b.id,
 (SELECT coalesce(sum(v.event_count),0)::bigint FROM sabinapp_metrics.commercial_monthly_counts v WHERE v.business_id=b.id AND v.event_kind='business_view'),
 (SELECT coalesce(sum(c.event_count),0)::bigint FROM sabinapp_metrics.commercial_monthly_counts c WHERE c.business_id=b.id AND c.event_kind='contact_click')
 FROM public.businesses b
 WHERE b.id=p_business_id AND auth.uid() IS NOT NULL
 AND public.is_current_user_adult()
 AND public.is_profile_complete(auth.uid())
 AND (public.is_business_owner(b.id) OR public.has_permission('admin.review_businesses'))
$function$;
DO $verify$
BEGIN
 IF (SELECT coalesce(sum(event_count),0) FROM sabinapp_metrics.ad_monthly_counts WHERE event_kind IN ('appearance','asset'))<>(SELECT count(*) FROM public.ad_impressions)
 OR (SELECT coalesce(sum(event_count),0) FROM sabinapp_metrics.ad_monthly_counts WHERE event_kind='click')<>(SELECT count(*) FROM public.ad_clicks)
 OR (SELECT coalesce(sum(event_count),0) FROM sabinapp_metrics.commercial_monthly_counts WHERE event_kind='business_view')<>(SELECT count(*) FROM public.page_views)
 OR (SELECT coalesce(sum(event_count),0) FROM sabinapp_metrics.commercial_monthly_counts WHERE event_kind='contact_click')<>(SELECT count(*) FROM public.contact_clicks)
 OR (SELECT coalesce(sum(event_count),0) FROM sabinapp_metrics.commercial_monthly_counts WHERE event_kind='search')<>(SELECT count(*) FROM public.search_logs) THEN
 RAISE EXCEPTION 'Monthly reconciliation failed';
 END IF;
END $verify$;
NOTIFY pgrst,'reload schema';
COMMIT;
