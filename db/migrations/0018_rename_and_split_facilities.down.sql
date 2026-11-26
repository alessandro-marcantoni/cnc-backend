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

-- Move slots and waiting-list entries back to the original type before dropping the zone types.
UPDATE facilities f
SET facility_type_id = src.id
FROM facility_zones z
JOIN facilities_catalog src ON src.name = z.source
JOIN facilities_catalog dst ON dst.name = z.name
WHERE f.facility_type_id = dst.id AND z.name <> z.source;

DELETE FROM members_waiting w
USING facility_zones z
JOIN facilities_catalog src ON src.name = z.source
JOIN facilities_catalog dst ON dst.name = z.name
WHERE w.facility_type_id = dst.id AND z.name <> z.source
  AND EXISTS (SELECT 1 FROM members_waiting o WHERE o.member_id = w.member_id AND o.facility_type_id = src.id);

UPDATE members_waiting w
SET facility_type_id = src.id
FROM facility_zones z
JOIN facilities_catalog src ON src.name = z.source
JOIN facilities_catalog dst ON dst.name = z.name
WHERE w.facility_type_id = dst.id AND z.name <> z.source;

DELETE FROM facilities_catalog c
USING facility_zones z
WHERE c.name = z.name AND z.name <> z.source;

-- Remove the slots this migration added, unless someone has rented them since.
DELETE FROM facilities f
USING (VALUES ('Posti Barca Piazzale Derive', 56, 66),
              ('Rastrelliera Esterna A',      35, 60),
              ('Deposito n.5',                21, 30),
              ('Deposito n.2',                21, 26),
              ('Deposito n.4',                21, 28)) AS a(name, first_slot, last_slot)
JOIN facilities_catalog c ON c.name = a.name
WHERE f.facility_type_id = c.id
  AND (CASE WHEN f.identifier ~ '^[0-9]+$' THEN f.identifier::int END) BETWEEN a.first_slot AND a.last_slot
  AND NOT EXISTS (SELECT 1 FROM rented_facilities rf WHERE rf.facility_id = f.id);

UPDATE facilities_catalog SET name = 'Canoe Rastrelliere Esterne', description = 'Canoe Rastrelliere Esterne'
WHERE name = 'Rastrelliera Esterna A';
UPDATE facilities_catalog SET name = 'Deposito SUP Chiuso', description = 'Deposito SUP Chiuso'
WHERE name = 'Deposito n.5';
UPDATE facilities_catalog SET name = 'Deposito Surf Lato Officina', description = 'Deposito Surf Lato Officina'
WHERE name = 'Deposito n.2';
UPDATE facilities_catalog SET name = 'Rastrelliera Tavole Chiusa', description = 'Rastrelliera Tavole Chiusa'
WHERE name = 'Deposito n.4';
UPDATE facilities_catalog SET name = 'Armadietti Grandi Legno', description = 'Armadietti Grandi Legno'
WHERE name = 'Deposito n.1 e n.3';

UPDATE facility_pricing_rules r
SET description = 'Prezzo speciale per ' || f.name || ' con ' || q.name,
    updated_at = now()
FROM facilities_catalog f, facilities_catalog q
WHERE f.id = r.facility_type_id
  AND q.id = r.required_facility_type_id
  AND (r.description IS NULL OR r.description LIKE 'Prezzo speciale per %');
