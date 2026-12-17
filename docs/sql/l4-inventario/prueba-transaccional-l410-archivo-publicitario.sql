BEGIN;
DO $test$
DECLARE c uuid:=gen_random_uuid(); a uuid:=gen_random_uuid(); n bigint; blocked boolean:=false;
BEGIN
 INSERT INTO sabinapp_metrics.ad_monthly_archive(month_start,campaign_id,asset_id,event_kind,event_count)
 VALUES ('2026-01-01',c,NULL,'appearance',11),('2026-01-01',c,a,'asset',23),('2026-01-01',c,a,'click',7);
 SELECT coalesce(sum(event_count),0) INTO n FROM sabinapp_metrics.ad_impression_counts WHERE campaign_id=c;
 IF n<>34 THEN RAISE EXCEPTION 'Combined impressions incorrect'; END IF;
 SELECT coalesce(sum(event_count),0) INTO n FROM sabinapp_metrics.ad_impression_counts WHERE campaign_id=c AND impression_kind='appearance';
 IF n<>11 THEN RAISE EXCEPTION 'Appearance count incorrect'; END IF;
 SELECT coalesce(sum(event_count),0) INTO n FROM sabinapp_metrics.ad_impression_counts WHERE campaign_id=c AND asset_id=a AND impression_kind='asset';
 IF n<>23 THEN RAISE EXCEPTION 'Asset count incorrect'; END IF;
 SELECT coalesce(sum(event_count),0) INTO n FROM sabinapp_metrics.ad_click_counts WHERE campaign_id=c AND asset_id=a;
 IF n<>7 THEN RAISE EXCEPTION 'Click count incorrect'; END IF;
 IF NOT EXISTS(SELECT 1 FROM sabinapp_metrics.ad_impression_counts WHERE campaign_id=c) OR EXISTS(SELECT 1 FROM public.ad_impressions WHERE campaign_id=c) THEN RAISE EXCEPTION 'Archived activity not detected independently'; END IF;
 BEGIN
 INSERT INTO sabinapp_metrics.ad_monthly_archive(month_start,campaign_id,asset_id,event_kind,event_count) VALUES('2026-01-01',c,NULL,'appearance',1);
 EXCEPTION WHEN unique_violation THEN blocked:=true;
 END;
 IF NOT blocked THEN RAISE EXCEPTION 'Duplicate archive bucket accepted'; END IF;
 blocked:=false;
 BEGIN
 INSERT INTO sabinapp_metrics.ad_monthly_archive(month_start,campaign_id,asset_id,event_kind,event_count) VALUES('2026-01-02',c,a,'click',1);
 EXCEPTION WHEN check_violation THEN blocked:=true;
 END;
 IF NOT blocked THEN RAISE EXCEPTION 'Invalid month accepted'; END IF;
END $test$;
ROLLBACK;