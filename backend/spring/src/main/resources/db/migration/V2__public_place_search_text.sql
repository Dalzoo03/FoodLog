-- Lowercase haystack for public-place search, indexed with pg_trgm for LIKE '%token%'.
-- See docs/decisions/0004-postgresql-pg-trgm.md.
CREATE EXTENSION IF NOT EXISTS pg_trgm;
ALTER TABLE public_place ADD COLUMN search_text TEXT GENERATED ALWAYS AS (lower(name || ' ' || address)) STORED;
CREATE INDEX public_place_search_trgm ON public_place USING gin (search_text gin_trgm_ops);
CREATE INDEX public_place_status ON public_place (business_status);
