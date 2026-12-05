-- Precomputed lowercase haystack so catalog search skips per-row LOWER/concat (~160k Seoul rows).
ALTER TABLE public_place ADD COLUMN search_text VARCHAR(800) GENERATED ALWAYS AS (LOWER(name || ' ' || address));
