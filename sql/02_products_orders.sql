-- Products and orders used by the agent's search_products and get_order_status tools.
-- All data below is fictional demo data.

create table techzone_products (
  id serial primary key,
  name text not null,
  brand text,
  category text,                 -- mobile / laptop / accessory
  price_egp numeric(10,2) not null,
  stock int not null default 0,
  search_keywords text,          -- Arabic keywords so "ايفون" matches "iPhone"
  updated_at timestamptz default now()
);

create table techzone_orders (
  id serial primary key,
  order_number text unique not null,   -- TZ-10001
  chat_id text not null,               -- Telegram owner of the order (used for the IDOR check)
  customer_name text,
  items text,
  total_egp numeric(10,2),
  status text not null check (status in
    ('processing','shipped','out_for_delivery','delivered','cancelled')),
  expected_delivery date,
  created_at timestamptz default now()
);

alter table techzone_products enable row level security;
alter table techzone_orders  enable row level security;

insert into techzone_products (name, brand, category, price_egp, stock, search_keywords) values
('iPhone 15 128GB',        'Apple',   'mobile',    42999, 7,  'ايفون 15 آيفون ابل'),
('iPhone 15 Pro 256GB',    'Apple',   'mobile',    58999, 3,  'ايفون 15 برو آيفون ابل'),
('iPhone 16 128GB',        'Apple',   'mobile',    51999, 0,  'ايفون 16 آيفون ابل'),
('Galaxy S24 256GB',       'Samsung', 'mobile',    39999, 5,  'سامسونج جالاكسي اس 24'),
('Galaxy A55 128GB',       'Samsung', 'mobile',    17999, 12, 'سامسونج جالاكسي اي 55'),
('Redmi Note 13 Pro',      'Xiaomi',  'mobile',    12499, 9,  'شاومي ريدمي نوت 13'),
('MacBook Air M3 13"',     'Apple',   'laptop',    64999, 2,  'ماك بوك اير لابتوب ابل'),
('Lenovo IdeaPad Slim 5',  'Lenovo',  'laptop',    32999, 4,  'لينوفو لابتوب'),
('AirPods Pro 2',          'Apple',   'accessory', 11999, 6,  'ايربودز سماعة ابل'),
('Anker 20W Charger',      'Anker',   'accessory',   899, 30, 'شاحن انكر');

-- Replace YOUR_TELEGRAM_CHAT_ID with your own Telegram chat id to test order lookups.
insert into techzone_orders (order_number, chat_id, customer_name, items, total_egp, status, expected_delivery) values
('TZ-10001', 'YOUR_TELEGRAM_CHAT_ID', 'Test User', 'iPhone 15 128GB',      42999, 'shipped',          current_date + 2),
('TZ-10002', 'YOUR_TELEGRAM_CHAT_ID', 'Test User', 'Anker 20W Charger x2',  1798, 'delivered',        current_date - 3),
('TZ-10003', '1111111111',            'Ahmed',     'Galaxy S24 256GB',     39999, 'out_for_delivery', current_date);  -- another customer's order (IDOR test)
