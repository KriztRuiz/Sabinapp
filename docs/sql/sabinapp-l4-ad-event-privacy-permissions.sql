-- Apply after beta uses get_admin_ad_metrics.
BEGIN;
REVOKE ALL PRIVILEGES ON TABLE public.ad_impressions, public.ad_clicks FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES (id,campaign_id,asset_id,page_path,business_id,session_key,shown_at,impression_kind) ON public.ad_impressions FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES (id,campaign_id,asset_id,page_path,business_id,session_key,clicked_at) ON public.ad_clicks FROM PUBLIC, anon, authenticated;
DO $verify$
DECLARE r text; t text;
BEGIN
 FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
  FOREACH t IN ARRAY ARRAY['public.ad_impressions','public.ad_clicks'] LOOP
   IF has_table_privilege(r,t,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') OR has_any_column_privilege(r,t,'SELECT,INSERT,UPDATE,REFERENCES') THEN RAISE EXCEPTION 'Residual ad event access: % %',r,t; END IF;
  END LOOP;
 END LOOP;
 IF NOT has_function_privilege('authenticated','public.get_admin_ad_metrics(uuid[])','EXECUTE') OR NOT has_function_privilege('authenticated','public.get_owner_ad_metrics_v2()','EXECUTE') THEN RAISE EXCEPTION 'Missing aggregate RPC'; END IF;
END $verify$;
NOTIFY pgrst,'reload schema';
COMMIT;
