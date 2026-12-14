-- Bounding-box lookup for location-ordered public-place search (GET /public-places?lat=&lon=).
-- Partial: the app searches open places by default, and rows without coordinates cannot be near anyone.
-- See docs/decisions/0006-public-place-nearby-search.md.
CREATE INDEX public_place_open_geo ON public_place (latitude, longitude)
    WHERE business_status = 'OPEN' AND latitude IS NOT NULL AND longitude IS NOT NULL;
