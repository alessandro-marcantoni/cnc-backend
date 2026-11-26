-- Client renamed the storage areas and split two of them into zones.
-- Slot numbers stay the same, so existing rentals keep pointing at the same physical slot.

-- =========================
-- DEPOSITI: rename in place, add the missing slots
-- =========================
UPDATE facilities_catalog SET name = 'Deposito n.5', description = 'Deposito n.5'
WHERE name = 'Deposito SUP Chiuso';

UPDATE facilities_catalog SET name = 'Deposito n.2', description = 'Deposito n.2'
WHERE name = 'Deposito Surf Lato Officina';

UPDATE facilities_catalog SET name = 'Deposito n.4', description = 'Deposito n.4'
WHERE name = 'Rastrelliera Tavole Chiusa';

UPDATE facilities_catalog SET name = 'Deposito n.1 e n.3', description = 'Deposito n.1 e n.3'
WHERE name = 'Armadietti Grandi Legno';

INSERT INTO facilities (facility_type_id, identifier)
SELECT c.id, s::text
FROM (VALUES ('Deposito n.5', 30), ('Deposito n.2', 26), ('Deposito n.4', 28)) AS d(name, last_slot)
JOIN facilities_catalog c ON c.name = d.name
CROSS JOIN LATERAL generate_series(1, d.last_slot) AS s
ON CONFLICT (facility_type_id, identifier) DO NOTHING;

-- =========================
-- ZONES: one catalog type per zone, numbering stays continuous across zones
-- =========================
CREATE TEMP TABLE facility_zones (source TEXT, name TEXT, first_slot INT, last_slot INT) ON COMMIT DROP;
INSERT INTO facility_zones VALUES
    ('Posti Barca Piazzale Derive', 'Posti Barca Mosconi',          1,  6),
    ('Posti Barca Piazzale Derive', 'Posti Barca Piazzale Derive',  7, 42),
    ('Posti Barca Piazzale Derive', 'Posti Barca Giardino',        43, 66),
    ('Rastrelliera Esterna A',      'Rastrelliera Esterna A',       1,  6),
    ('Rastrelliera Esterna A',      'Rastrelliera Esterna B',       7, 12),
    ('Rastrelliera Esterna A',      'Rastrelliera Esterna C',      13, 22),
    ('Rastrelliera Esterna A',      'Rastrelliera Esterna D',      23, 32),
    ('Rastrelliera Esterna A',      'Rastrelliera Esterna E',      33, 42),
    ('Rastrelliera Esterna A',      'Rastrelliera Esterna F',      43, 52),
    ('Rastrelliera Esterna A',      'Rastrelliera Esterna G',      53, 60);

-- The first external rack keeps the old catalog row, so its id, rentals and waiting list carry over.
UPDATE facilities_catalog SET name = 'Rastrelliera Esterna A', description = 'Rastrelliera Esterna A'
WHERE name = 'Canoe Rastrelliere Esterne';

-- New zone types copy price and flags from the type they split from.
INSERT INTO facilities_catalog (name, description, suggested_price, has_boat, has_leerboard)
SELECT z.name, z.name, src.suggested_price, src.has_boat, src.has_leerboard
FROM facility_zones z
JOIN facilities_catalog src ON src.name = z.source
WHERE z.name <> z.source;

-- Move existing slots to their zone by number.
UPDATE facilities f
SET facility_type_id = dst.id
FROM facility_zones z
JOIN facilities_catalog src ON src.name = z.source
JOIN facilities_catalog dst ON dst.name = z.name
WHERE f.facility_type_id = src.id
  AND z.name <> z.source
  AND (CASE WHEN f.identifier ~ '^[0-9]+$' THEN f.identifier::int END) BETWEEN z.first_slot AND z.last_slot;

INSERT INTO facilities (facility_type_id, identifier)
SELECT c.id, s::text
FROM facility_zones z
JOIN facilities_catalog c ON c.name = z.name
CROSS JOIN LATERAL generate_series(z.first_slot, z.last_slot) AS s
ON CONFLICT (facility_type_id, identifier) DO NOTHING;

-- New zone types get the same discount rules as the type they split from.
INSERT INTO facility_pricing_rules (facility_type_id, required_facility_type_id, special_price, currency, active)
SELECT dst.id, r.required_facility_type_id, r.special_price, r.currency, r.active
FROM facility_zones z
JOIN facilities_catalog src ON src.name = z.source
JOIN facilities_catalog dst ON dst.name = z.name
JOIN facility_pricing_rules r ON r.facility_type_id = src.id
WHERE z.name <> z.source
ON CONFLICT (facility_type_id, required_facility_type_id) DO NOTHING;

-- =========================
-- PRICING RULE DESCRIPTIONS: rebuild from the current names
-- =========================
UPDATE facility_pricing_rules r
SET description = 'Prezzo speciale per ' || f.name || ' con ' || q.name,
    updated_at = now()
FROM facilities_catalog f, facilities_catalog q
WHERE f.id = r.facility_type_id
  AND q.id = r.required_facility_type_id
  AND (r.description IS NULL OR r.description LIKE 'Prezzo speciale per %');
