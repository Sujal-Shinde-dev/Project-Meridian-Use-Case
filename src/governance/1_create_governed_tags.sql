-- STEP 1: create the governed tags. Run ONCE; a second run gives ALREADY_EXISTS.
-- Governed tags accept only the values listed here.
CREATE GOVERNED TAG sensitivity
  DESCRIPTION 'How sensitive the data is'
  VALUES ('public', 'internal', 'restricted');

CREATE GOVERNED TAG pii_type
  DESCRIPTION 'Type of personal data'
  VALUES ('free_text', 'location');

CREATE GOVERNED TAG medallion_layer
  DESCRIPTION 'Layer of the data platform'
  VALUES ('landing', 'bronze', 'silver', 'gold', 'support');
