-- ============================================================================
-- COMPLETE DATABASE SETUP FOR HASSY PICKLEBALL BOOKING PLATFORM
-- ============================================================================
-- Run this ENTIRE script in Supabase SQL Editor to set up your database
-- 
-- This includes:
-- 1. All database migrations (schema, tables, functions, RLS policies)
-- 2. Demo/seed data (club, courts, products, pricing rules)
-- 3. Admin user creation (admin@pickle.com / admin123)
--
-- Project: https://irrdobjmawkmbczsmwxn.supabase.co
-- ============================================================================

-- STEP 1: EXTENSIONS
-- ============================================================================
create extension if not exists btree_gist;
create extension if not exists citext;
create extension if not exists pgcrypto;

-- STEP 2: ENUMS
-- ============================================================================
create type court_environment as enum ('indoor', 'outdoor');

create type booking_status as enum (
  'pending',
  'awaiting_payment',
  'confirmed',
  'cancelled',
  'completed'
);

create type payment_method as enum ('cash', 'card', 'bank_transfer', 'gcash', 'online');

create type payment_status as enum ('pending', 'paid', 'refunded', 'failed');

create type block_kind as enum ('maintenance', 'league', 'private', 'closed');

create type product_type as enum ('addon', 'cafe');

create type customer_tier as enum ('standard', 'regular', 'pro');

create type staff_role as enum ('admin', 'staff');

create type rate_kind as enum ('fixed', 'amount_delta', 'percent_delta');

-- STEP 3: HELPER FUNCTIONS
-- ============================================================================
create or replace function set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- STEP 4: CORE TABLES
-- ============================================================================

-- Clubs
create table clubs (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  timezone text not null default 'Asia/Manila',
  currency char(3) not null default 'PHP',
  opens_at time not null default '06:00',
  closes_at time not null default '22:00',
  slot_minutes smallint not null default 30 check (slot_minutes in (15, 30, 60)),
  min_duration_minutes smallint not null default 60,
  max_duration_minutes smallint not null default 240,
  phone text,
  cancellation_window_hours smallint not null default 24,
  group_booking_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint clubs_hours_ordered check (closes_at > opens_at),
  constraint clubs_duration_ordered check (max_duration_minutes >= min_duration_minutes)
);

create trigger clubs_set_updated_at
  before update on clubs
  for each row execute function set_updated_at();

-- Courts
create table courts (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references clubs (id) on delete cascade,
  name text not null,
  slug text not null,
  surface text not null,
  environment court_environment not null default 'outdoor',
  is_tournament_grade boolean not null default false,
  blurb text,
  notes text[],
  tags text[] not null default '{}',
  includes text[] not null default '{}',
  hero_image_url text,
  base_price_cents integer not null check (base_price_cents >= 0),
  capacity smallint not null default 4 check (capacity > 0),
  sort_order smallint not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (club_id, slug)
);

create index courts_club_active_idx on courts (club_id) where is_active;

create trigger courts_set_updated_at
  before update on courts
  for each row execute function set_updated_at();

-- Pricing Rules
create table pricing_rules (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references clubs (id) on delete cascade,
  court_id uuid references courts (id) on delete cascade,
  label text not null,
  days_of_week smallint[] not null default '{}',
  starts_at_time time,
  ends_at_time time,
  min_duration_minutes smallint,
  applies_to_tier customer_tier,
  kind rate_kind not null,
  value_cents integer,
  value_percent numeric(6, 3),
  priority smallint not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint pricing_rules_window_ordered
    check (starts_at_time is null or ends_at_time is null or ends_at_time > starts_at_time),
  constraint pricing_rules_dow_valid
    check (days_of_week <@ array[0, 1, 2, 3, 4, 5, 6]::smallint[]),
  constraint pricing_rules_value_matches_kind check (
    (kind = 'percent_delta' and value_percent is not null and value_cents is null)
    or (kind in ('fixed', 'amount_delta') and value_cents is not null and value_percent is null)
  )
);

create index pricing_rules_lookup_idx on pricing_rules (club_id, priority) where is_active;

create trigger pricing_rules_set_updated_at
  before update on pricing_rules
  for each row execute function set_updated_at();

-- Availability Blocks
create table availability_blocks (
  id uuid primary key default gen_random_uuid(),
  court_id uuid not null references courts (id) on delete cascade,
  kind block_kind not null default 'maintenance',
  reason text,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  constraint availability_blocks_ordered check (ends_at > starts_at),
  constraint availability_blocks_no_overlap
    exclude using gist (
      court_id with =,
      tstzrange(starts_at, ends_at, '[)') with &&
    )
);

create index availability_blocks_court_window_idx on availability_blocks (court_id, starts_at, ends_at);

-- Products
create table products (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references clubs (id) on delete cascade,
  name text not null,
  description text,
  type product_type not null,
  price_cents integer not null check (price_cents >= 0),
  has_quantity boolean not null default true,
  image_url text,
  sort_order smallint not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index products_club_type_idx on products (club_id, type) where is_active;

create trigger products_set_updated_at
  before update on products
  for each row execute function set_updated_at();

-- Staff
create table staff (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users (id) on delete cascade,
  club_id uuid not null references clubs (id) on delete cascade,
  role staff_role not null default 'staff',
  full_name text not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create index staff_club_idx on staff (club_id) where is_active;

-- Customers
create table customers (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references clubs (id) on delete cascade,
  auth_user_id uuid references auth.users (id) on delete set null,
  full_name text not null,
  email citext not null,
  phone text,
  tier customer_tier not null default 'standard',
  total_spend_cents bigint not null default 0 check (total_spend_cents >= 0),
  bookings_count integer not null default 0 check (bookings_count >= 0),
  last_visit_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (club_id, email)
);

create trigger customers_set_updated_at
  before update on customers
  for each row execute function set_updated_at();

-- Bookings
create table bookings (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references clubs (id) on delete cascade,
  reference text not null unique,
  customer_id uuid references customers (id) on delete set null,
  contact_name text not null,
  contact_email citext not null,
  contact_phone text,
  status booking_status not null default 'pending',
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  courts_subtotal_cents integer not null default 0 check (courts_subtotal_cents >= 0),
  items_subtotal_cents integer not null default 0 check (items_subtotal_cents >= 0),
  total_cents integer not null default 0 check (total_cents >= 0),
  will_present_id boolean not null default false,
  notes text,
  confirmed_at timestamptz,
  cancelled_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint bookings_window_ordered check (ends_at > starts_at)
);

create index bookings_club_window_idx on bookings (club_id, starts_at);
create index bookings_customer_idx on bookings (customer_id);
create index bookings_contact_email_idx on bookings (contact_email);

create trigger bookings_set_updated_at
  before update on bookings
  for each row execute function set_updated_at();

-- Booking Courts
create table booking_courts (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references bookings (id) on delete cascade,
  court_id uuid not null references courts (id) on delete restrict,
  status booking_status not null default 'pending',
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  price_cents integer not null check (price_cents >= 0),
  created_at timestamptz not null default now(),
  constraint booking_courts_window_ordered check (ends_at > starts_at),
  constraint booking_courts_no_double_booking
    exclude using gist (
      court_id with =,
      tstzrange(starts_at, ends_at, '[)') with &&
    ) where (status in ('pending', 'awaiting_payment', 'confirmed', 'completed'))
);

create index booking_courts_booking_idx on booking_courts (booking_id);
create index booking_courts_court_window_idx on booking_courts (court_id, starts_at, ends_at);

-- Sync booking status to booking_courts
create or replace function sync_booking_courts_status()
returns trigger
language plpgsql
as $$
begin
  if new.status is distinct from old.status then
    update booking_courts set status = new.status where booking_id = new.id;
  end if;
  return new;
end;
$$;

create trigger bookings_sync_court_status
  after update of status on bookings
  for each row execute function sync_booking_courts_status();

-- Booking Items
create table booking_items (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references bookings (id) on delete cascade,
  product_id uuid references products (id) on delete set null,
  name_snapshot text not null,
  unit_price_cents integer not null check (unit_price_cents >= 0),
  quantity smallint not null default 1 check (quantity > 0),
  line_total_cents integer generated always as (unit_price_cents * quantity) stored,
  created_at timestamptz not null default now()
);

create index booking_items_booking_idx on booking_items (booking_id);

-- Payments
create table payments (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references bookings (id) on delete cascade,
  method payment_method not null,
  status payment_status not null default 'pending',
  amount_cents integer not null check (amount_cents >= 0),
  external_reference text,
  paid_at timestamptz,
  refunded_at timestamptz,
  recorded_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index payments_booking_idx on payments (booking_id);

create trigger payments_set_updated_at
  before update on payments
  for each row execute function set_updated_at();

-- Payment Methods (how the club accepts payment)
create table payment_methods (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references clubs (id) on delete cascade,
  method payment_method not null,
  label text not null,
  account_name text,
  account_number text,
  instructions text,
  qr_image_url text,
  requires_proof boolean not null default false,
  sort_order smallint not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index payment_methods_club_active_idx on payment_methods (club_id, sort_order) where is_active;

create trigger payment_methods_set_updated_at
  before update on payment_methods
  for each row execute function set_updated_at();

-- STEP 5: ADDITIONAL FUNCTIONS
-- ============================================================================

-- Generate booking reference
create or replace function generate_booking_reference()
returns text
language plpgsql
as $$
declare
  chars text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  result text := '';
  i integer;
begin
  for i in 1..8 loop
    result := result || substr(chars, floor(random() * length(chars) + 1)::integer, 1);
  end loop;
  return result;
end;
$$;

-- Check if user is staff
create or replace function is_staff(p_club_id uuid)
returns boolean
language plpgsql
security definer
as $$
begin
  return exists (
    select 1 from staff
    where user_id = auth.uid()
      and club_id = p_club_id
      and is_active = true
  );
end;
$$;

-- Check if user is club admin
create or replace function is_club_admin(p_club_id uuid)
returns boolean
language plpgsql
security definer
as $$
begin
  return exists (
    select 1 from staff
    where user_id = auth.uid()
      and club_id = p_club_id
      and role = 'admin'
      and is_active = true
  );
end;
$$;

-- STEP 6: ROW LEVEL SECURITY (RLS)
-- ============================================================================

alter table clubs enable row level security;
alter table courts enable row level security;
alter table pricing_rules enable row level security;
alter table availability_blocks enable row level security;
alter table products enable row level security;
alter table staff enable row level security;
alter table customers enable row level security;
alter table bookings enable row level security;
alter table booking_courts enable row level security;
alter table booking_items enable row level security;
alter table payments enable row level security;
alter table payment_methods enable row level security;

-- Public read access for most catalog tables
create policy "Public can read clubs" on clubs for select using (true);
create policy "Public can read courts" on courts for select using (is_active);
create policy "Public can read active pricing rules" on pricing_rules for select using (is_active);
create policy "Public can read products" on products for select using (is_active);
create policy "Public can read active payment methods" on payment_methods for select using (is_active);

-- Staff can read their own record
create policy "Staff can read self" on staff for select using (user_id = auth.uid());

-- Staff can manage their club's data
create policy "Staff can read club data" on courts for select using (
  exists (select 1 from staff where staff.user_id = auth.uid() and staff.club_id = courts.club_id and staff.is_active)
);

create policy "Admin can manage courts" on courts for all using (
  exists (select 1 from staff where staff.user_id = auth.uid() and staff.club_id = courts.club_id and staff.role = 'admin' and staff.is_active)
);

-- Bookings: customers can see their own, staff can see all for their club
create policy "Users can read own bookings" on bookings for select using (
  contact_email = (select email from auth.users where id = auth.uid())
  or exists (select 1 from staff where user_id = auth.uid() and club_id = bookings.club_id and is_active)
);

create policy "Staff can manage bookings" on bookings for all using (
  exists (select 1 from staff where user_id = auth.uid() and club_id = bookings.club_id and is_active)
);

-- Customers can insert their own bookings
create policy "Anyone can create bookings" on bookings for insert with check (true);

-- Booking courts and items inherit booking access
create policy "Users can read booking courts" on booking_courts for select using (
  exists (
    select 1 from bookings 
    where bookings.id = booking_courts.booking_id 
    and (bookings.contact_email = (select email from auth.users where id = auth.uid())
         or exists (select 1 from staff where user_id = auth.uid() and club_id = bookings.club_id and is_active))
  )
);

create policy "Users can read booking items" on booking_items for select using (
  exists (
    select 1 from bookings 
    where bookings.id = booking_items.booking_id 
    and (bookings.contact_email = (select email from auth.users where id = auth.uid())
         or exists (select 1 from staff where user_id = auth.uid() and club_id = bookings.club_id and is_active))
  )
);

-- STEP 7: SEED DATA
-- ============================================================================

-- Insert demo club
insert into clubs (
  id, name, slug, timezone, currency, opens_at, closes_at,
  min_duration_minutes, phone, cancellation_window_hours, group_booking_note
)
values (
  '00000000-0000-4000-8000-000000000001',
  'Baseline Pickleball Club',
  'baseline',
  'Asia/Manila',
  'PHP',
  '06:00',
  '22:00',
  30,
  '(555) 019-8842',
  12,
  'Book two adjacent courts and we will set up the divider net.'
);

-- Insert demo courts
insert into courts (
  club_id, name, slug, surface, environment, is_tournament_grade,
  blurb, notes, tags, includes, base_price_cents, sort_order
)
values
  ('00000000-0000-4000-8000-000000000001', 'Court 1 — Center', 'court-1',
   'Cushioned acrylic', 'indoor', true,
   'Our tournament-grade show court with tiered seating.',
   array['Non-marking shoes required', 'Court cameras available on request', 'Air conditioned year round'],
   array['Tournament', 'Seating', 'Air-conditioned'],
   array['Net and posts', 'Scoreboard', 'Towel service'],
   90000, 1),
  ('00000000-0000-4000-8000-000000000001', 'Court 2 — Center', 'court-2',
   'Cushioned acrylic', 'indoor', true,
   'Identical surface to Court 1, no seating tier.',
   array['Non-marking shoes required', 'Coaching can be added to any slot'],
   array['Tournament', 'Air-conditioned'],
   array['Net and posts', 'Scoreboard'],
   85000, 2),
  ('00000000-0000-4000-8000-000000000001', 'Court 3 — Garden', 'court-3',
   'Textured concrete', 'outdoor', false,
   'Open-air court shaded until mid-afternoon.',
   array['Play may pause during rain', 'Lights on automatically after 7pm'],
   array['Outdoor', 'Shaded'],
   array['Net and posts'],
   60000, 3),
  ('00000000-0000-4000-8000-000000000001', 'Court 4 — Garden', 'court-4',
   'Textured concrete', 'outdoor', false,
   'Open-air court beside the café terrace.',
   array['Play may pause during rain', 'Café orders can be delivered courtside'],
   array['Outdoor', 'Near café'],
   array['Net and posts'],
   60000, 4),
  ('00000000-0000-4000-8000-000000000001', 'Court 5 — Covered', 'court-5',
   'Sport tile', 'outdoor', false,
   'Roofed but open-sided — playable in light rain.',
   array['Playable in light rain', 'Open sided, so expect a breeze'],
   array['Covered', 'All-weather'],
   array['Net and posts', 'Bench seating'],
   70000, 5),
  ('00000000-0000-4000-8000-000000000001', 'Court 6 — Covered', 'court-6',
   'Sport tile', 'outdoor', false,
   'Our quietest court, furthest from the lobby.',
   array['Furthest court from the lobby — allow a few extra minutes'],
   array['Covered', 'Quiet'],
   array['Net and posts', 'Bench seating'],
   70000, 6);

-- Insert demo products
insert into products (club_id, name, description, type, price_cents, has_quantity, sort_order)
values
  ('00000000-0000-4000-8000-000000000001', 'Paddle rental', 'Graphite paddle, per session', 'addon', 20000, true, 1),
  ('00000000-0000-4000-8000-000000000001', 'Ball tube (3)', 'Outdoor-rated balls', 'addon', 45000, true, 2),
  ('00000000-0000-4000-8000-000000000001', 'Ball machine', 'Includes setup, per hour', 'addon', 60000, false, 3),
  ('00000000-0000-4000-8000-000000000001', 'Coaching add-on', '30 minutes with a club pro', 'addon', 120000, false, 4),
  ('00000000-0000-4000-8000-000000000001', 'Cold brew', null, 'cafe', 15000, true, 5),
  ('00000000-0000-4000-8000-000000000001', 'Electrolyte bottle', null, 'cafe', 8000, true, 6),
  ('00000000-0000-4000-8000-000000000001', 'Protein bowl', null, 'cafe', 28000, true, 7),
  ('00000000-0000-4000-8000-000000000001', 'Banana bread slice', null, 'cafe', 12000, true, 8);

-- Insert pricing rules
insert into pricing_rules (club_id, label, days_of_week, starts_at_time, ends_at_time, kind, value_percent, priority)
values
  ('00000000-0000-4000-8000-000000000001', 'Weekday off-peak (before 4pm)',
   array[1, 2, 3, 4, 5]::smallint[], '06:00', '16:00', 'percent_delta', -20.000, 10),
  ('00000000-0000-4000-8000-000000000001', 'Weekday prime time (4pm onward)',
   array[1, 2, 3, 4, 5]::smallint[], '16:00', '22:00', 'percent_delta', 15.000, 20),
  ('00000000-0000-4000-8000-000000000001', 'Weekend surcharge',
   array[0, 6]::smallint[], null, null, 'percent_delta', 25.000, 30);

insert into pricing_rules (club_id, label, days_of_week, applies_to_tier, kind, value_percent, priority)
values
  ('00000000-0000-4000-8000-000000000001', 'Pro member discount',
   '{}'::smallint[], 'pro', 'percent_delta', -15.000, 40);

-- Insert payment methods
insert into payment_methods (
  club_id, method, label, account_name, account_number, instructions,
  requires_proof, sort_order
)
values
  ('00000000-0000-4000-8000-000000000001', 'gcash', 'GCash',
   'Baseline Pickleball Club', '0917 123 4567',
   'Send the exact total to the number above, then upload the receipt screenshot. Your court is held for 30 minutes while we verify.',
   true, 1),
  ('00000000-0000-4000-8000-000000000001', 'bank_transfer', 'Bank transfer (BPI)',
   'Baseline Pickleball Club Inc.', '1234-5678-90',
   'Transfer the exact total and upload the confirmation screenshot. Transfers after 5pm are verified the next morning.',
   true, 2),
  ('00000000-0000-4000-8000-000000000001', 'cash', 'Pay at the desk',
   null, null,
   'Settle in cash when you arrive. Please come 10 minutes before your slot so we can check you in.',
   false, 3);

-- STEP 8: CREATE ADMIN USER - PREPARATION
-- ============================================================================
-- Note: We cannot directly insert into auth.users via SQL in hosted Supabase.
-- You must create the user via the Supabase Dashboard first, then run the
-- function below to link them to the staff table.
--
-- TO CREATE THE ADMIN USER:
-- 1. Go to: Authentication → Users in your Supabase Dashboard
-- 2. Click "Add user" → "Create new user"
-- 3. Email: admin@pickle.com
-- 4. Password: admin123
-- 5. Check "Auto Confirm User"
-- 6. Click "Create user"
-- 7. Copy the User ID (UUID) from the users table
-- 8. Run the function below, replacing YOUR_USER_ID with the actual UUID
--
-- OR use the helper function after creating the user in dashboard:

-- Helper function to add staff record for existing auth user
CREATE OR REPLACE FUNCTION add_admin_staff(user_email TEXT)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID;
    v_club_id UUID := '00000000-0000-4000-8000-000000000001';
BEGIN
    -- Find the user by email
    SELECT id INTO v_user_id
    FROM auth.users
    WHERE email = user_email;
    
    IF v_user_id IS NULL THEN
        RETURN 'ERROR: User with email ' || user_email || ' not found. Please create the user in Authentication first.';
    END IF;
    
    -- Check if staff record already exists
    IF EXISTS (SELECT 1 FROM staff WHERE user_id = v_user_id) THEN
        -- Update existing record
        UPDATE staff
        SET is_active = true, role = 'admin', full_name = 'Admin User'
        WHERE user_id = v_user_id;
        
        RETURN 'SUCCESS: Staff record updated for user ' || v_user_id::text;
    ELSE
        -- Insert new staff record
        INSERT INTO staff (user_id, club_id, role, full_name, is_active)
        VALUES (v_user_id, v_club_id, 'admin', 'Admin User', true);
        
        RETURN 'SUCCESS: Admin staff record created for user ' || v_user_id::text;
    END IF;
END;
$$;

-- After creating admin@pickle.com in the Dashboard, uncomment and run this:
-- SELECT add_admin_staff('admin@pickle.com');

-- ============================================================================
-- SETUP COMPLETE!
-- ============================================================================
-- 
-- ✅ Database schema created
-- ✅ Demo data inserted (Baseline Pickleball Club with 6 courts)
-- 
-- NEXT STEPS TO CREATE ADMIN USER:
-- 
-- 1. In Supabase Dashboard, go to: Authentication → Users
-- 2. Click "Add user" → "Create new user"
-- 3. Fill in:
--    - Email: admin@pickle.com
--    - Password: admin123
--    - Check "Auto Confirm User" ✓
-- 4. Click "Create user"
-- 5. Run this command in SQL Editor:
--    SELECT add_admin_staff('admin@pickle.com');
-- 
-- Then sign in at: http://localhost:3000/staff/sign-in
-- ============================================================================
