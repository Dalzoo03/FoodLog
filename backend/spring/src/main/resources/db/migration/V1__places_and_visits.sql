CREATE TABLE public_place (
    id UUID PRIMARY KEY,
    source VARCHAR(40) NOT NULL,
    district_code VARCHAR(40) NOT NULL,
    management_id VARCHAR(100) NOT NULL,
    name VARCHAR(200) NOT NULL,
    address VARCHAR(500) NOT NULL,
    category VARCHAR(100) NOT NULL,
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION,
    business_status VARCHAR(20) NOT NULL CHECK (business_status IN ('OPEN', 'CLOSED', 'OTHER')),
    source_updated_at VARCHAR(40) NOT NULL,
    imported_at TIMESTAMP WITH TIME ZONE NOT NULL,
    UNIQUE(source, district_code, management_id),
    CHECK ((latitude IS NULL AND longitude IS NULL) OR
           (latitude IS NOT NULL AND longitude IS NOT NULL AND latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180))
);
CREATE TABLE restaurant (
    id UUID PRIMARY KEY,
    origin VARCHAR(20) NOT NULL CHECK (origin IN ('PUBLIC_DATA', 'MANUAL')),
    public_place_id UUID REFERENCES public_place(id),
    name VARCHAR(200) NOT NULL,
    address VARCHAR(500) NOT NULL,
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    UNIQUE(public_place_id),
    CHECK ((origin = 'PUBLIC_DATA' AND public_place_id IS NOT NULL) OR (origin = 'MANUAL' AND public_place_id IS NULL)),
    CHECK ((latitude IS NULL AND longitude IS NULL) OR
           (latitude IS NOT NULL AND longitude IS NOT NULL AND latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180))
);
CREATE TABLE visit (
    id UUID PRIMARY KEY,
    restaurant_id UUID NOT NULL REFERENCES restaurant(id),
    visited_on DATE NOT NULL,
    memo VARCHAR(10000) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL
);
CREATE INDEX visit_restaurant_date ON visit(restaurant_id, visited_on DESC);
