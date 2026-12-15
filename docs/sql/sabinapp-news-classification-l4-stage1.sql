BEGIN;
ALTER TABLE public.news_candidates
 ADD COLUMN ai_content_classification text NOT NULL DEFAULT 'unclassified',
 ADD COLUMN ai_content_warnings text[] NOT NULL DEFAULT '{}',
 ADD COLUMN content_classification text NOT NULL DEFAULT 'unclassified',
 ADD COLUMN content_warnings text[] NOT NULL DEFAULT '{}',
 ADD COLUMN classified_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 ADD COLUMN classified_at timestamptz,
 ADD COLUMN classification_notes text;
ALTER TABLE public.local_news
 ADD COLUMN content_classification text NOT NULL DEFAULT 'unclassified',
 ADD COLUMN content_warnings text[] NOT NULL DEFAULT '{}';
ALTER TABLE public.news_candidates ADD CONSTRAINT l4_news_candidates_ai_classification_check CHECK (
 ai_content_classification IN ('unclassified','general','sensitive','restricted')
 AND COALESCE(array_ndims(ai_content_warnings),1)=1
 AND array_position(ai_content_warnings,NULL::text) IS NULL
 AND cardinality(ai_content_warnings)<=8
 AND ai_content_warnings <@ ARRAY['violence','crime','accident','death','substances','sexual_content','self_harm','other_sensitive']::text[]
 AND (ai_content_classification NOT IN ('unclassified','general') OR cardinality(ai_content_warnings)=0)
);
ALTER TABLE public.news_candidates ADD CONSTRAINT l4_news_candidates_editorial_classification_check CHECK (
 content_classification IN ('unclassified','general','sensitive','restricted')
 AND COALESCE(array_ndims(content_warnings),1)=1
 AND array_position(content_warnings,NULL::text) IS NULL
 AND cardinality(content_warnings)<=8
 AND content_warnings <@ ARRAY['violence','crime','accident','death','substances','sexual_content','self_harm','other_sensitive']::text[]
 AND (content_classification NOT IN ('unclassified','general') OR cardinality(content_warnings)=0)
);
ALTER TABLE public.local_news ADD CONSTRAINT l4_local_news_editorial_classification_check CHECK (
 content_classification IN ('unclassified','general','sensitive','restricted')
 AND COALESCE(array_ndims(content_warnings),1)=1
 AND array_position(content_warnings,NULL::text) IS NULL
 AND cardinality(content_warnings)<=8
 AND content_warnings <@ ARRAY['violence','crime','accident','death','substances','sexual_content','self_harm','other_sensitive']::text[]
 AND (content_classification NOT IN ('unclassified','general') OR cardinality(content_warnings)=0)
);
ALTER TABLE public.news_candidates ADD CONSTRAINT l4_news_candidates_classification_notes_check CHECK (classification_notes IS NULL OR char_length(classification_notes)<=1000), ADD CONSTRAINT l4_news_candidates_classification_metadata_check CHECK ((content_classification='unclassified' AND classified_at IS NULL AND classified_by IS NULL) OR (content_classification<>'unclassified' AND classified_at IS NOT NULL));
NOTIFY pgrst, 'reload schema';
COMMIT;