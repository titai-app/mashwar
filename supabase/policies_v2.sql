-- مشوار سيدي سالم — صلاحيات النسخة الجديدة
-- التشغيل: مرة واحدة بعد apply_all.sql (SQL Editor → New query → الصق → Run)
-- مفيش هنا أي بيانات، صلاحيات بس، فممكن تتشغل أكتر من مرة بأمان.

-- 1) استقبال طلبات العملاء من التطبيق قبل تفعيل تسجيل الدخول للعميل
drop policy if exists orders_anon_insert on orders;
create policy orders_anon_insert on orders for insert to anon with check (true);

drop policy if exists order_items_anon_insert on order_items;
create policy order_items_anon_insert on order_items for insert to anon with check (true);

-- 2) صاحب التطبيق يقدر يشيل محل من الظهور (مسح)
drop policy if exists stores_owner_delete on stores;
create policy stores_owner_delete on stores for delete using (is_owner());

-- 3) المحل يربط نفسه بمحل لسه مش مربوط بحساب (مرة واحدة بس)
drop policy if exists stores_claim_unowned on stores;
create policy stores_claim_unowned on stores for update to authenticated
  using (owner_id is null) with check (owner_id = auth.uid());

-- 4) الأمان: ممنوع أي حساب يرقّي نفسه لصاحب التطبيق
revoke update on profiles from anon, authenticated;
grant update (name, phone) on profiles to authenticated;

-- 5) فهرس للطلبات حسب الحالة
create index if not exists orders_status_idx on orders (status, created_at desc);

-- 6) ملاحظة: ترقية حساب محمود لصاحب التطبيق بتتعمل من هنا مرة واحدة:
-- update profiles set role = 'owner' where id = (select id from auth.users where email = 'الايميل');

-- ============================================================
-- اتفاقية التشغيل — حقول وجداول جديدة (نفس الملف، آمن لو اتشغل أكتر من مرة)
-- ============================================================

-- 7) حقول المحل والطلب والحساب
alter table stores add column if not exists commission_pct numeric(4,1) not null default 10;
alter table stores add column if not exists is_active boolean not null default true;
alter table profiles add column if not exists is_blocked boolean not null default false;
alter table profiles add column if not exists photo_url text;
alter table orders add column if not exists courier_name text;
alter table orders add column if not exists courier_photo text;
alter table orders add column if not exists refusal_fee int not null default 0;

-- 8) مكان الدليفري (آخر نقطة معروفة لكل طلب)
create table if not exists courier_locations (
  order_id uuid primary key references orders (id) on delete cascade,
  courier_id uuid references profiles (id) on delete set null,
  lat double precision not null,
  lon double precision not null,
  updated_at timestamptz not null default now()
);
alter table courier_locations enable row level security;

drop policy if exists courier_loc_read on courier_locations;
create policy courier_loc_read on courier_locations for select using (true);

drop policy if exists courier_loc_write on courier_locations;
create policy courier_loc_write on courier_locations for insert to authenticated
  with check (true);

drop policy if exists courier_loc_update on courier_locations;
create policy courier_loc_update on courier_locations for update to authenticated
  using (true) with check (true);

-- 9) الدليفري يشوف الطلبات اللي في الطريق ويستلمها
drop policy if exists orders_courier_take on orders;
create policy orders_courier_take on orders for update to authenticated
  using (status in ('preparing', 'on_the_way'))
  with check (courier_id = auth.uid() or courier_id is null);

-- 10) التقرير اليومي لصاحب التطبيق (دالة، مش مفتوحة لأي حد)
create or replace function owner_daily_report(days int default 14)
returns table (day date, orders bigint, rejected bigint, delivery_fees bigint, commission bigint)
language plpgsql stable security definer as $$
begin
  if not is_owner() then
    raise exception 'not allowed';
  end if;
  return query
    select (o.created_at at time zone 'Africa/Cairo')::date as day,
           count(*)::bigint as orders,
           count(*) filter (where o.status = 'canceled')::bigint as rejected,
           coalesce(sum(o.delivery_fee), 0)::bigint as delivery_fees,
           coalesce(sum(round(o.subtotal * coalesce(s.commission_pct, 10) / 100.0)), 0)::bigint as commission
    from orders o
    left join stores s on s.id = o.store_id
    where o.created_at >= now() - (days || ' days')::interval
    group by 1
    order by 1 desc;
end $$;

-- 11) «طلب خارج الموجود» — نص حر مع الطلب، والمحل يحدد سعره لو عايز
alter table orders add column if not exists custom_request text;
alter table order_items add column if not exists is_custom boolean not null default false;
