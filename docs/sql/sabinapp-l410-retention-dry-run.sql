-- L4.10: diagnostico reproducible, SOLO LECTURA. Los intervalos son propuestas.
-- No elimina, anonimiza, archiva ni modifica registros.
BEGIN READ ONLY;
WITH inventory AS (
 SELECT 'search_logs' AS dataset, '30 days' AS proposed_window, count(*) AS total, min(created_at) AS oldest, max(created_at) AS newest, count(*) FILTER (WHERE created_at < now()-interval '30 days') AS beyond_window FROM public.search_logs
 UNION ALL SELECT 'page_views','90 days',count(*),min(created_at),max(created_at),count(*) FILTER (WHERE created_at<now()-interval '90 days') FROM public.page_views
 UNION ALL SELECT 'contact_clicks','90 days',count(*),min(created_at),max(created_at),count(*) FILTER (WHERE created_at<now()-interval '90 days') FROM public.contact_clicks
 UNION ALL SELECT 'ad_impressions','90 days',count(*),min(shown_at),max(shown_at),count(*) FILTER (WHERE shown_at<now()-interval '90 days') FROM public.ad_impressions
 UNION ALL SELECT 'ad_clicks','90 days',count(*),min(clicked_at),max(clicked_at),count(*) FILTER (WHERE clicked_at<now()-interval '90 days') FROM public.ad_clicks
 UNION ALL SELECT 'ad_event_rate_counters','48 hours (existing)',count(*),min(minute_bucket),max(minute_bucket),count(*) FILTER (WHERE minute_bucket<now()-interval '48 hours') FROM public.ad_event_rate_counters
 UNION ALL SELECT 'guardian_link_invites','7 days after expiry/invalidation',count(*),min(created_at),max(created_at),count(*) FILTER (WHERE greatest(expires_at,coalesce(invalidated_at,expires_at))<now()-interval '7 days') FROM public.guardian_link_invites
 UNION ALL SELECT 'business_notice_acceptances_unused','30 days',count(*),min(accepted_at),max(accepted_at),count(*) FILTER (WHERE accepted_at<now()-interval '30 days') FROM public.business_notice_acceptances WHERE consumed_at IS NULL
)
SELECT * FROM inventory ORDER BY dataset;

-- No identities, session keys, payment references, or event payloads.
SELECT c.status::text AS campaign_status,'impressions:'||i.impression_kind AS event_kind,count(*) AS total,count(*) FILTER (WHERE i.shown_at<now()-interval '90 days') AS beyond_window
FROM public.ad_impressions i JOIN public.ad_campaigns c ON c.id=i.campaign_id GROUP BY 1,2
UNION ALL
SELECT c.status::text,'clicks',count(*),count(*) FILTER (WHERE a.clicked_at<now()-interval '90 days')
FROM public.ad_clicks a JOIN public.ad_campaigns c ON c.id=a.campaign_id GROUP BY 1
ORDER BY 1,2;

-- References that may destroy or retain dependent evidence when deleting an account.
SELECT conrelid::regclass::text AS child,confrelid::regclass::text AS parent,
 CASE confdeltype WHEN 'a' THEN 'NO ACTION' WHEN 'r' THEN 'RESTRICT' WHEN 'c' THEN 'CASCADE' WHEN 'n' THEN 'SET NULL' WHEN 'd' THEN 'SET DEFAULT' END AS on_delete,
 count(*) AS constraints
FROM pg_constraint WHERE contype='f' AND confrelid IN ('public.profiles'::regclass,'auth.users'::regclass,'public.businesses'::regclass,'public.ad_campaigns'::regclass,'public.privacy_requests'::regclass,'public.legal_document_versions'::regclass)
GROUP BY 1,2,3 ORDER BY 2,1,3;
COMMIT;
