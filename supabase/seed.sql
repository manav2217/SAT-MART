-- Sample catalog so the apps have data before the Turnover Center sync is connected.
-- external_id values mimic Turnover Center codes; the real sync will overwrite/extend them.

insert into public.categories (external_id, name, sort_order) values
  ('GRP-KIRANA',    'Kirana & Staples',     1),
  ('GRP-OIL',       'Oil & Ghee',           2),
  ('GRP-SNACKS',    'Snacks & Biscuits',    3),
  ('GRP-BEVERAGES', 'Beverages',            4),
  ('GRP-DAIRY',     'Dairy & Bakery',       5),
  ('GRP-COSMETIC',  'Cosmetics & Beauty',   6),
  ('GRP-PERSONAL',  'Personal Care',        7),
  ('GRP-HOME',      'Home & Cleaning',      8),
  ('GRP-GENERAL',   'General Store',        9)
on conflict (external_id) do nothing;

with c as (select id, external_id from public.categories)
insert into public.items
  (external_id, barcode, name, brand, unit, mrp, price, stock, gst_rate, category_id, source, is_featured, synced_at)
select v.external_id, v.barcode, v.name, v.brand, v.unit, v.mrp, v.price, v.stock, v.gst, c.id, 'turnover', v.featured, now()
from (values
  ('TC-1001', '8901725181222', 'Aashirvaad Shudh Chakki Atta', 'Aashirvaad', '5 kg',    305, 279, 40, 0,  'GRP-KIRANA', true),
  ('TC-1002', '8906001200041', 'India Gate Basmati Rice Classic', 'India Gate', '1 kg', 230, 199, 25, 5, 'GRP-KIRANA', false),
  ('TC-1003', '8901058000276', 'Tata Salt',               'Tata',        '1 kg',     28,  27, 120, 0,  'GRP-KIRANA', false),
  ('TC-1004', '8904004400779', 'Toor Dal',                'Loose',       '1 kg',    180, 165, 60, 0,  'GRP-KIRANA', false),
  ('TC-1005', '8901030700113', 'Sugar',                   'Loose',       '1 kg',     50,  46, 200, 0, 'GRP-KIRANA', false),
  ('TC-1101', '8901088002011', 'Fortune Sunflower Oil',   'Fortune',     '1 L',     175, 155, 35, 5,  'GRP-OIL', true),
  ('TC-1102', '8901262150019', 'Amul Pure Ghee',          'Amul',        '1 L',     650, 620, 12, 12, 'GRP-OIL', false),
  ('TC-1201', '8901719110016', 'Parle-G Biscuits',        'Parle',       '800 g',    90,  85, 80, 18, 'GRP-SNACKS', false),
  ('TC-1202', '8901491101837', 'Lay''s Classic Salted',   'Lay''s',      '52 g',     20,  20, 100, 12,'GRP-SNACKS', true),
  ('TC-1203', '8904063200012', 'Haldiram''s Aloo Bhujia', 'Haldiram''s', '400 g',   110, 99, 30, 12,  'GRP-SNACKS', false),
  ('TC-1301', '8901764012273', 'Coca-Cola',               'Coca-Cola',   '750 ml',   40,  40, 48, 28, 'GRP-BEVERAGES', false),
  ('TC-1302', '8901058851427', 'Tata Tea Gold',           'Tata',        '500 g',   320, 289, 22, 5,  'GRP-BEVERAGES', true),
  ('TC-1303', '8901030865231', 'Bru Instant Coffee',      'Bru',         '100 g',   220, 210, 3, 18,  'GRP-BEVERAGES', false),
  ('TC-1401', '8901262010016', 'Amul Butter',             'Amul',        '500 g',   285, 280, 15, 12, 'GRP-DAIRY', false),
  ('TC-1402', '8906004860017', 'Britannia Bread',         'Britannia',   '400 g',    45,  45, 0, 0,   'GRP-DAIRY', false),
  ('TC-1501', '8901030736471', 'Lakme 9to5 Primer Matte Lipstick', 'Lakme', '3.6 g', 650, 520, 10, 18, 'GRP-COSMETIC', true),
  ('TC-1502', '8901138511548', 'Maybelline Colossal Kajal', 'Maybelline', '0.35 g', 249, 219, 18, 18, 'GRP-COSMETIC', false),
  ('TC-1503', '8901030835661', 'Pond''s Bright Beauty Face Wash', 'Pond''s', '100 g', 199, 175, 20, 18, 'GRP-COSMETIC', false),
  ('TC-1504', '8901399011450', 'Nivea Soft Light Moisturising Cream', 'Nivea', '100 ml', 299, 269, 14, 18, 'GRP-COSMETIC', false),
  ('TC-1601', '8901030789187', 'Dove Cream Beauty Bathing Bar', 'Dove', '3 x 100 g', 216, 189, 25, 18, 'GRP-PERSONAL', false),
  ('TC-1602', '8901314010315', 'Colgate Strong Teeth Toothpaste', 'Colgate', '200 g', 120, 108, 40, 18, 'GRP-PERSONAL', false),
  ('TC-1603', '8901030809396', 'Clinic Plus Shampoo',     'Clinic Plus', '340 ml',  210, 185, 2, 18,  'GRP-PERSONAL', false),
  ('TC-1701', '8901030616056', 'Surf Excel Easy Wash',    'Surf Excel',  '1 kg',    150, 140, 30, 18, 'GRP-HOME', false),
  ('TC-1702', '8901030597140', 'Vim Dishwash Gel',        'Vim',         '500 ml',  115, 105, 26, 18, 'GRP-HOME', false),
  ('TC-1703', '8901396312017', 'Harpic Toilet Cleaner',   'Harpic',      '1 L',     220, 199, 18, 18, 'GRP-HOME', false),
  ('TC-1801', '8901287011524', 'Classmate Notebook',      'Classmate',   '172 pages', 60, 55, 50, 12, 'GRP-GENERAL', false),
  ('TC-1802', '8901157001015', 'Eveready AA Batteries',   'Eveready',    'Pack of 4', 80, 76, 24, 18, 'GRP-GENERAL', false),
  ('TC-1803', '8904131200013', 'Good Knight Gold Flash Refill', 'Good Knight', '45 ml', 85, 79, 20, 18, 'GRP-GENERAL', false)
) as v(external_id, barcode, name, brand, unit, mrp, price, stock, gst, grp, featured)
join c on c.external_id = v.grp
on conflict (external_id) do nothing;
