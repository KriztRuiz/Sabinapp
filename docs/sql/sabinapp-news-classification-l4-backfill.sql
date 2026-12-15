BEGIN;
WITH sensitive(id,warnings) AS (VALUES
 ('d1774a57-d805-4b9b-8da8-eb68d0eafdb4'::uuid,ARRAY['crime']::text[]),
 ('ae42ae40-817f-4896-955f-63b72f380a2a'::uuid,ARRAY['accident']::text[]),
 ('452db8ce-5e13-43d9-866a-106d7620c94c'::uuid,ARRAY['violence','death']::text[]),
 ('b0ed5ecf-c7ad-4d1a-93cd-31c6d623bed0'::uuid,ARRAY['violence','crime']::text[])
)
UPDATE public.local_news n SET content_classification='sensitive',content_warnings=s.warnings FROM sensitive s WHERE n.id=s.id AND n.content_classification='unclassified';
UPDATE public.local_news SET content_classification='general' WHERE content_classification='unclassified' AND id IN ('958c6748-b22a-4ac7-bb72-ce0d0e4e9775','1dc0615d-b639-4892-aebf-c309e15bc83b','d2d2f62e-ea61-4be9-b0a5-76592c84fcdc','71090c26-dbaa-4471-be8a-491a2fc49361','f22f981c-6960-462f-b6c8-17faa424b334','0126a05a-b0cd-477b-b158-58c0c12970a6','512b6533-4652-4bd0-810b-cc523d9f25bc','d5810ebd-6fb5-4654-8569-a29a10135094','f5399fbe-6277-4ab1-a1d3-ca4a39b1c3c6');
UPDATE public.news_candidates c SET content_classification=n.content_classification,content_warnings=n.content_warnings,classified_at=now(),classification_notes='Clasificacion inicial de contenido almacenado durante auditoria L4; sin revision de fuente externa.' FROM public.local_news n WHERE c.published_news_id=n.id AND c.status='published' AND c.content_classification='unclassified' AND n.content_classification IN ('general','sensitive');
COMMIT;