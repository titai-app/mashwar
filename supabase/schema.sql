-- مشوار سيدي سالم — سكيما قاعدة البيانات (Supabase / Postgres)
-- التشغيل: SQL Editor في مشروع سوبابيز، مرة واحدة.

create extension if not exists "pgcrypto";

-- ============ أنواع ============
do $$ begin
  create type user_role as enum ('customer', 'merchant', 'courier', 'owner');
exception when duplicate_object then null; end $$;

do $$ begin
  create type order_status as enum ('received', 'preparing', 'on_the_way', 'delivered', 'canceled');
exception when duplicate_object then null; end $$;

-- ============ الحسابات ============
create table if not exists profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  phone text unique,
  name text,
  role user_role not null default 'customer',
  created_at timestamptz not null default now()
);

-- ============ المحلات ============
create table if not exists stores (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  category text not null check (category in ('restaurants', 'market', 'pharmacy', 'shops')),
  phone text,
  address text,
  is_open boolean not null default true,
  delivery_fee int not null default 10,
  min_order int not null default 0,
  rating numeric(2, 1) not null default 0,
  prep_time text,
  owner_id uuid references profiles (id) on delete set null,
  created_at timestamptz not null default now()
);

-- ============ الأصناف ============
create table if not exists items (
  id uuid primary key default gen_random_uuid(),
  store_id uuid not null references stores (id) on delete cascade,
  name text not null,
  description text,
  price int not null check (price >= 0),
  unit text not null default 'قطعة',
  is_available boolean not null default true,
  created_at timestamptz not null default now()
);
create index if not exists items_store_idx on items (store_id);

-- ============ الطلبات ============
create table if not exists orders (
  id uuid primary key default gen_random_uuid(),
  code bigint generated always as identity (start 1000),
  customer_id uuid references profiles (id) on delete set null,
  store_id uuid references stores (id) on delete set null,
  courier_id uuid references profiles (id) on delete set null,
  status order_status not null default 'received',
  payment_method text not null default 'cash',
  address text not null,
  phone text not null,
  notes text,
  subtotal int not null default 0,
  delivery_fee int not null default 0,
  total int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists orders_customer_idx on orders (customer_id, created_at desc);
create index if not exists orders_store_idx on orders (store_id, created_at desc);
create index if not exists orders_courier_idx on orders (courier_id, created_at desc);

create table if not exists order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references orders (id) on delete cascade,
  item_id uuid references items (id) on delete set null,
  name text not null,
  price int not null,
  qty int not null check (qty > 0)
);
create index if not exists order_items_order_idx on order_items (order_id);

-- ============ الصلاحيات ============
create or replace function is_owner() returns boolean
language sql stable as $$
  select exists (
    select 1 from profiles p where p.id = auth.uid() and p.role = 'owner'
  );
$$;

create or replace function my_role() returns user_role
language sql stable as $$
  select coalesce((select role from profiles where id = auth.uid()), 'customer'::user_role);
$$;

alter table profiles enable row level security;
alter table stores enable row level security;
alter table items enable row level security;
alter table orders enable row level security;
alter table order_items enable row level security;

-- الحساب: كل واحد يشوف ويعدّل ملفه، والمالك يشوف الكل
drop policy if exists profiles_self_read on profiles;
create policy profiles_self_read on profiles for select
  using (id = auth.uid() or is_owner());

drop policy if exists profiles_self_update on profiles;
create policy profiles_self_update on profiles for update
  using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists profiles_self_insert on profiles;
create policy profiles_self_insert on profiles for insert
  with check (id = auth.uid());

-- المحلات والأصناف: قراءة عامة (التطبيق بيقرأ المنيو من غير تسجيل)
drop policy if exists stores_public_read on stores;
create policy stores_public_read on stores for select using (true);

drop policy if exists items_public_read on items;
create policy items_public_read on items for select using (true);

-- المحل بيعدّل بياناته، والمالك بيعدّل أي حاجة
drop policy if exists stores_merchant_write on stores;
create policy stores_merchant_write on stores for update
  using (owner_id = auth.uid() or is_owner())
  with check (owner_id = auth.uid() or is_owner());

drop policy if exists stores_owner_insert on stores;
create policy stores_owner_insert on stores for insert with check (is_owner());

drop policy if exists items_merchant_write on items;
create policy items_merchant_write on items for all
  using (
    is_owner() or exists (select 1 from stores s where s.id = items.store_id and s.owner_id = auth.uid())
  )
  with check (
    is_owner() or exists (select 1 from stores s where s.id = items.store_id and s.owner_id = auth.uid())
  );

-- الطلبات: العميل بيعمل طلب ويشوف طلباته، المحل يشوف طلباته، الدليفري يشوف المتاح واللي معاه، المالك الكل
drop policy if exists orders_customer_insert on orders;
create policy orders_customer_insert on orders for insert
  with check (customer_id = auth.uid());

drop policy if exists orders_read on orders;
create policy orders_read on orders for select
  using (
    customer_id = auth.uid()
    or courier_id = auth.uid()
    or is_owner()
    or exists (select 1 from stores s where s.id = orders.store_id and s.owner_id = auth.uid())
  );

drop policy if exists orders_update on orders;
create policy orders_update on orders for update
  using (
    is_owner()
    or exists (select 1 from stores s where s.id = orders.store_id and s.owner_id = auth.uid())
    or (my_role() = 'courier' and (courier_id = auth.uid() or courier_id is null))
  )
  with check (true);

drop policy if exists order_items_read on order_items;
create policy order_items_read on order_items for select
  using (
    exists (
      select 1 from orders o
      where o.id = order_items.order_id
        and (
          o.customer_id = auth.uid()
          or o.courier_id = auth.uid()
          or is_owner()
          or exists (select 1 from stores s where s.id = o.store_id and s.owner_id = auth.uid())
        )
    )
  );

drop policy if exists order_items_insert on order_items;
create policy order_items_insert on order_items for insert
  with check (
    exists (select 1 from orders o where o.id = order_items.order_id and o.customer_id = auth.uid())
  );

-- ============ تحديث وقت الطلب ============
create or replace function touch_order() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists orders_touch on orders;
create trigger orders_touch before update on orders
  for each row execute function touch_order();
