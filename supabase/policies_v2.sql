-- =====================================================================
-- مشوار سيدي سالم — الصلاحيات والأمان (نسخة v3 المصحّحة)
--
-- التشغيل: Supabase → SQL Editor → الصق الملف كله → Run.
-- آمن لو اتشغّل أكتر من مرة. مفيش أي بيانات هنا — أعمدة ودوال وتريجرز وسياسات بس.
-- لازم يتشغّل بعد apply_all.sql.
-- =====================================================================

-- ============ 1) أعمدة وجداول الاتفاقية ============
alter table stores add column if not exists commission_pct numeric(4,1) not null default 10;
alter table stores add column if not exists is_active boolean not null default true;
alter table profiles add column if not exists is_blocked boolean not null default false;
alter table profiles add column if not exists photo_url text;
alter table orders add column if not exists courier_name text;
alter table orders add column if not exists courier_photo text;
alter table orders add column if not exists refusal_fee int not null default 0;
alter table orders add column if not exists custom_request text;
alter table orders add column if not exists customer_name text;
alter table order_items add column if not exists is_custom boolean not null default false;

create table if not exists courier_locations (
  order_id uuid primary key references orders (id) on delete cascade,
  courier_id uuid references profiles (id) on delete set null,
  lat double precision not null,
  lon double precision not null,
  updated_at timestamptz not null default now()
);
alter table courier_locations enable row level security;

create index if not exists orders_status_idx on orders (status, created_at desc);

-- ============ 2) الدوال المساعدة ============
-- كلها SECURITY DEFINER مع search_path محدود، عشان تمنع التكرار اللانهائي في السياسات
create or replace function is_owner() returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from profiles p where p.id = auth.uid() and p.role = 'owner');
$$;

create or replace function my_role() returns user_role
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((select role from profiles where id = auth.uid()), 'customer'::user_role);
$$;

create or replace function is_blocked() returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((select p.is_blocked from profiles p where p.id = auth.uid()), false);
$$;

-- اسم العميل لطلب معيّن — للمحل والدليفري وصاحب التطبيق بس (الاسم بس، مش البروفايل)
create or replace function order_customer_name(p_order uuid) returns text
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(o.customer_name, p.name)
  from orders o
  left join profiles p on p.id = o.customer_id
  where o.id = p_order
    and (
      o.customer_id = auth.uid()
      or o.courier_id = auth.uid()
      or is_owner()
      or exists (select 1 from stores s where s.id = o.store_id and s.owner_id = auth.uid())
    );
$$;

-- التقرير اليومي لصاحب التطبيق
create or replace function owner_daily_report(days int default 14)
returns table (day date, orders bigint, rejected bigint, delivery_fees bigint, commission bigint)
language plpgsql stable security definer set search_path = public, pg_temp as $$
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

-- ============ 3) حساب الفلوس في السيرفر ============
-- سعر البند بيتأخد من جدول items، وأي سعر أو إجمالي جاي من التطبيق بيتجاهل
create or replace function order_items_set_price() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_item items;
begin
  if new.item_id is not null then
    select * into v_item from items where id = new.item_id;
    if v_item.id is null then
      raise exception 'item not found';
    end if;
    new.price := v_item.price;
    new.name := v_item.name;
    new.is_custom := false;
  end if;
  return new;
end $$;

create or replace function order_items_sync_totals() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_order uuid; v_sub int;
begin
  v_order := coalesce(new.order_id, old.order_id);
  select coalesce(sum(price * qty), 0) into v_sub from order_items where order_id = v_order;
  update orders set subtotal = v_sub, total = v_sub + delivery_fee where id = v_order;
  return coalesce(new, old);
end $$;

-- الطلب الجديد: رسوم التوصيل من المحل، والإجمالي يتحسب من البنود بعد كده
create or replace function orders_set_defaults() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.store_id is not null then
    new.delivery_fee := coalesce((select s.delivery_fee from stores s where s.id = new.store_id), new.delivery_fee);
  end if;
  new.subtotal := 0;
  new.total := new.delivery_fee;
  return new;
end $$;

-- حد بسيط للطلبات: 12 طلب/ساعة لنفس الرقم و60 طلب/دقيقة للقاعدة كلها
create or replace function orders_rate_limit() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare c_phone int; c_minute int;
begin
  select count(*) into c_phone from orders where phone = new.phone and created_at > now() - interval '1 hour';
  if c_phone >= 12 then raise exception 'too many orders for this phone'; end if;
  select count(*) into c_minute from orders where created_at > now() - interval '1 minute';
  if c_minute >= 60 then raise exception 'too many orders right now'; end if;
  return new;
end $$;

-- ============ 4) حماية الحقول الحساسة ============
create or replace function guard_store_update() returns trigger language plpgsql as $$
begin
  if auth.uid() is null or current_user in ('postgres', 'supabase_admin') then
    return new;
  end if;
  if not is_owner() then
    if new.commission_pct is distinct from old.commission_pct then raise exception 'commission_pct is owner-only'; end if;
    if new.is_active is distinct from old.is_active then raise exception 'is_active is owner-only'; end if;
    if new.owner_id is distinct from old.owner_id then raise exception 'owner_id is owner-only'; end if;
  end if;
  return new;
end $$;

create or replace function guard_order_update() returns trigger language plpgsql as $$
begin
  if auth.uid() is null or current_user in ('postgres', 'supabase_admin') then
    return new;
  end if;
  if is_owner() then
    return new;
  end if;

  -- حقول الهوية والفلوس مقفولة على صاحب التطبيق
  if new.customer_id is distinct from old.customer_id
     or new.store_id is distinct from old.store_id
     or new.subtotal is distinct from old.subtotal
     or new.delivery_fee is distinct from old.delivery_fee
     or new.total is distinct from old.total
     or new.address is distinct from old.address
     or new.phone is distinct from old.phone
     or new.payment_method is distinct from old.payment_method
     or new.custom_request is distinct from old.custom_request
     or new.created_at is distinct from old.created_at then
    raise exception 'order details are locked';
  end if;

  -- العميل يقدر بس يلغي طلبه وهو لسه received
  if new.customer_id = auth.uid()
     and old.courier_id is distinct from auth.uid()
     and not exists (select 1 from stores s where s.id = old.store_id and s.owner_id = auth.uid()) then
    if new.status <> 'canceled' or old.status <> 'received' then
      raise exception 'customer can only cancel a received order';
    end if;
    if new.courier_id is distinct from old.courier_id
       or new.courier_name is distinct from old.courier_name
       or new.courier_photo is distinct from old.courier_photo
       or new.refusal_fee is distinct from old.refusal_fee
       or new.notes is distinct from old.notes then
      raise exception 'not allowed';
    end if;
  end if;
  return new;
end $$;

drop trigger if exists stores_guard on stores;
create trigger stores_guard before update on stores for each row execute function guard_store_update();

drop trigger if exists orders_guard on orders;
create trigger orders_guard before update on orders for each row execute function guard_order_update();

drop trigger if exists orders_set_defaults on orders;
create trigger orders_set_defaults before insert on orders for each row execute function orders_set_defaults();

drop trigger if exists orders_rate_limit on orders;
create trigger orders_rate_limit before insert on orders for each row execute function orders_rate_limit();

drop trigger if exists order_items_set_price on order_items;
create trigger order_items_set_price before insert on order_items for each row execute function order_items_set_price();

drop trigger if exists order_items_sync_totals on order_items;
create trigger order_items_sync_totals after insert or update or delete on order_items for each row execute function order_items_sync_totals();

-- ============ 5) السياسات ============
-- الحسابات
drop policy if exists profiles_self_read on profiles;
create policy profiles_self_read on profiles for select
  using (id = auth.uid() or is_owner());

drop policy if exists profiles_self_update on profiles;
create policy profiles_self_update on profiles for update
  using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists profiles_self_insert on profiles;
create policy profiles_self_insert on profiles for insert to authenticated
  with check (id = auth.uid() and role = 'customer');

-- المحلات (مفيش ربط محل ذاتي — صاحب التطبيق هو اللي بيربط من لوحة التحكم)
drop policy if exists stores_claim_unowned on stores;

drop policy if exists stores_public_read on stores;
create policy stores_public_read on stores for select using (true);

drop policy if exists stores_merchant_write on stores;
create policy stores_merchant_write on stores for update
  using ((owner_id = auth.uid() or is_owner()) and not is_blocked())
  with check ((owner_id = auth.uid() or is_owner()) and not is_blocked());

drop policy if exists stores_owner_insert on stores;
create policy stores_owner_insert on stores for insert with check (is_owner());

drop policy if exists stores_owner_delete on stores;
create policy stores_owner_delete on stores for delete using (is_owner());

-- الأصناف
drop policy if exists items_public_read on items;
create policy items_public_read on items for select using (true);

drop policy if exists items_merchant_write on items;
create policy items_merchant_write on items for all
  using (
    not is_blocked() and (
      is_owner() or exists (select 1 from stores s where s.id = items.store_id and s.owner_id = auth.uid())
    )
  )
  with check (
    not is_blocked() and (
      is_owner() or exists (select 1 from stores s where s.id = items.store_id and s.owner_id = auth.uid())
    )
  );

-- الطلبات
drop policy if exists orders_anon_insert on orders;
create policy orders_anon_insert on orders for insert to anon with check (true);

drop policy if exists orders_customer_insert on orders;
create policy orders_customer_insert on orders for insert
  with check (customer_id = auth.uid() and not is_blocked());

drop policy if exists orders_read on orders;
create policy orders_read on orders for select
  using (
    customer_id = auth.uid()
    or courier_id = auth.uid()
    or is_owner()
    or exists (select 1 from stores s where s.id = orders.store_id and s.owner_id = auth.uid())
    or (my_role() = 'courier' and status in ('preparing', 'on_the_way') and (courier_id is null or courier_id = auth.uid()))
  );

drop policy if exists orders_update on orders;
create policy orders_update on orders for update
  using (
    not is_blocked() and (
      is_owner()
      or exists (select 1 from stores s where s.id = orders.store_id and s.owner_id = auth.uid())
      or (my_role() = 'courier' and (courier_id = auth.uid() or courier_id is null))
    )
  )
  with check (true);

drop policy if exists orders_courier_take on orders;
create policy orders_courier_take on orders for update to authenticated
  using (
    status in ('preparing', 'on_the_way')
    and my_role() = 'courier'
    and not is_blocked()
    and (courier_id is null or courier_id = auth.uid())
  )
  with check (my_role() = 'courier' and (courier_id is null or courier_id = auth.uid()));

drop policy if exists orders_customer_cancel on orders;
create policy orders_customer_cancel on orders for update to authenticated
  using (customer_id = auth.uid() and status = 'received')
  with check (customer_id = auth.uid() and status = 'canceled');

-- بنود الطلب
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
  with check (exists (select 1 from orders o where o.id = order_items.order_id and o.customer_id = auth.uid()));

drop policy if exists order_items_anon_insert on order_items;
create policy order_items_anon_insert on order_items for insert to anon with check (true);

-- مكان الدليفري
drop policy if exists courier_loc_read on courier_locations;
create policy courier_loc_read on courier_locations for select to authenticated
  using (
    exists (
      select 1 from orders o
      where o.id = courier_locations.order_id
        and (
          o.customer_id = auth.uid()
          or o.courier_id = auth.uid()
          or is_owner()
          or exists (select 1 from stores s where s.id = o.store_id and s.owner_id = auth.uid())
        )
    )
  );

drop policy if exists courier_loc_write on courier_locations;
create policy courier_loc_write on courier_locations for insert to authenticated
  with check (
    not is_blocked() and exists (
      select 1 from orders o where o.id = courier_locations.order_id and (o.courier_id = auth.uid() or is_owner())
    )
  );

drop policy if exists courier_loc_update on courier_locations;
create policy courier_loc_update on courier_locations for update to authenticated
  using (
    exists (
      select 1 from orders o where o.id = courier_locations.order_id and (o.courier_id = auth.uid() or is_owner())
    )
  )
  with check (
    not is_blocked() and exists (
      select 1 from orders o where o.id = courier_locations.order_id and (o.courier_id = auth.uid() or is_owner())
    )
  );

-- ============ 6) الصلاحيات ============
revoke update on profiles from anon, authenticated;
grant update (name, phone, photo_url) on profiles to authenticated;

revoke insert on profiles from anon, authenticated;
grant insert (id, name, phone) on profiles to authenticated;

revoke truncate, references, trigger on all tables in schema public from anon, authenticated;

revoke execute on function order_customer_name(uuid) from public;
revoke execute on function order_customer_name(uuid) from anon;
grant execute on function order_customer_name(uuid) to authenticated;

revoke execute on function owner_daily_report(int) from public;
revoke execute on function owner_daily_report(int) from anon;
grant execute on function owner_daily_report(int) to authenticated;

-- ============ 7) سعر البنود المخصصة (الطلب الخارج الموجود) ============
-- المحل يقدر يحدد سعر البند المخصص بس (is_custom = true)، وسعر بس
create or replace function guard_order_item_update() returns trigger language plpgsql as $$
begin
  if auth.uid() is null or current_user in ('postgres', 'supabase_admin') then
    return new;
  end if;
  if is_owner() then
    return new;
  end if;
  if not old.is_custom then
    raise exception 'only custom items can be repriced';
  end if;
  if new.order_id is distinct from old.order_id
     or new.item_id is distinct from old.item_id
     or new.name is distinct from old.name
     or new.qty is distinct from old.qty
     or new.is_custom is distinct from old.is_custom then
    raise exception 'only price can be changed';
  end if;
  if new.price is null or new.price < 0 then
    raise exception 'invalid price';
  end if;
  return new;
end $$;

drop trigger if exists order_items_guard on order_items;
create trigger order_items_guard before update on order_items for each row execute function guard_order_item_update();

drop policy if exists order_items_merchant_price on order_items;
create policy order_items_merchant_price on order_items for update to authenticated
  using (
    is_custom
    and not is_blocked()
    and exists (
      select 1 from orders o join stores s on s.id = o.store_id
      where o.id = order_items.order_id and s.owner_id = auth.uid()
    )
  )
  with check (
    is_custom
    and not is_blocked()
    and exists (
      select 1 from orders o join stores s on s.id = o.store_id
      where o.id = order_items.order_id and s.owner_id = auth.uid()
    )
  );

-- صلاحية تعديل عمود السعر بس على بنود الطلب
revoke update on order_items from anon, authenticated;
grant update (price) on order_items to authenticated;

-- ============ 8) دوال التطبيق للعميل (anon) ============
-- العميل مش مسجل دخول، فكل حاجة بتحصل عن طريق دوال security definer
-- ومفيش أي مبلغ بيتقبل من بره: الأسعار بتتقرا من جدول items في السيرفر.

create or replace function create_order(
  p_name text,
  p_phone text,
  p_address text,
  p_store uuid,
  p_items jsonb
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_store stores;
  v_order orders;
  v_item jsonb;
  v_id uuid;
  v_qty int;
  v_count int := 0;
begin
  if p_phone is null or length(regexp_replace(p_phone, '\D', '', 'g')) < 8 then
    raise exception 'رقم الموبايل مطلوب';
  end if;
  if p_address is null or length(btrim(p_address)) = 0 then
    raise exception 'العنوان مطلوب';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'السلة فاضية';
  end if;
  if auth.uid() is not null and is_blocked() then
    raise exception 'الحساب موقوف';
  end if;

  select * into v_store from stores where id = p_store;
  if v_store.id is null then
    raise exception 'المحل مش موجود';
  end if;
  if not v_store.is_active or not v_store.is_open then
    raise exception 'المحل مقفول';
  end if;

  insert into orders (store_id, customer_id, customer_name, address, phone)
  values (p_store, auth.uid(), nullif(btrim(coalesce(p_name, '')), ''), btrim(p_address), btrim(p_phone))
  returning * into v_order;

  for v_item in select * from jsonb_array_elements(p_items) loop
    begin
      v_id := (v_item->>'item_id')::uuid;
    exception when others then
      raise exception 'بند غير صحيح';
    end;
    v_qty := coalesce((v_item->>'qty')::int, 1);
    if v_qty < 1 or v_qty > 50 then
      raise exception 'كمية غير صحيحة';
    end if;
    if not exists (select 1 from items i where i.id = v_id and i.store_id = p_store and i.is_available) then
      raise exception 'بند مش موجود في المحل ده';
    end if;
    insert into order_items (order_id, item_id, name, price, qty)
    select v_order.id, i.id, i.name, i.price, v_qty from items i where i.id = v_id;
    v_count := v_count + 1;
  end loop;

  select * into v_order from orders where id = v_order.id;

  return jsonb_build_object(
    'id', v_order.id,
    'code', v_order.code,
    'status', v_order.status,
    'store_name', v_store.name,
    'customer_name', v_order.customer_name,
    'address', v_order.address,
    'phone', v_order.phone,
    'subtotal', v_order.subtotal,
    'delivery_fee', v_order.delivery_fee,
    'total', v_order.total,
    'items_count', v_count,
    'expected_time', v_store.prep_time,
    'created_at', v_order.created_at
  );
end $$;

create or replace function cancel_order(p_order uuid, p_phone text) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v orders;
begin
  if p_order is null or p_phone is null then
    return jsonb_build_object('result', 'not_allowed');
  end if;
  select * into v from orders where id = p_order;
  if v.id is null then
    return jsonb_build_object('result', 'not_found');
  end if;
  if regexp_replace(coalesce(v.phone, ''), '\D', '', 'g') <> regexp_replace(btrim(p_phone), '\D', '', 'g') then
    return jsonb_build_object('result', 'not_allowed');
  end if;
  if v.status <> 'received' then
    return jsonb_build_object('result', 'not_allowed', 'status', v.status);
  end if;
  update orders set status = 'canceled' where id = p_order;
  return jsonb_build_object('result', 'canceled', 'status', 'canceled');
end $$;

create or replace function get_order(p_order uuid, p_phone text) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v orders;
begin
  if p_order is null or p_phone is null then
    return null;
  end if;
  select * into v from orders where id = p_order;
  if v.id is null then
    return null;
  end if;
  if regexp_replace(coalesce(v.phone, ''), '\D', '', 'g') <> regexp_replace(btrim(p_phone), '\D', '', 'g') then
    return null;
  end if;
  return jsonb_build_object(
    'id', v.id,
    'code', v.code,
    'status', v.status,
    'customer_name', v.customer_name,
    'courier_name', v.courier_name,
    'courier_photo', v.courier_photo,
    'subtotal', v.subtotal,
    'delivery_fee', v.delivery_fee,
    'total', v.total,
    'created_at', v.created_at,
    'updated_at', v.updated_at
  );
end $$;

revoke execute on function create_order(text, text, text, uuid, jsonb) from public;
grant execute on function create_order(text, text, text, uuid, jsonb) to anon, authenticated;

revoke execute on function cancel_order(uuid, text) from public;
grant execute on function cancel_order(uuid, text) to anon, authenticated;

revoke execute on function get_order(uuid, text) from public;
grant execute on function get_order(uuid, text) to anon, authenticated;

-- ملاحظة: ترقية حساب محمود لصاحب التطبيق بتتعمل مرة واحدة من هنا:
-- update profiles set role = 'owner' where id = (select id from auth.users where email = 'الايميل');

-- ============================================================
-- الدليفري (إضافة): نوع الحساب، الموافقة، الإتاحة، أجر المشوار، حالات المشوار
-- ============================================================

alter table profiles add column if not exists is_approved boolean not null default false;
alter table profiles add column if not exists is_available boolean not null default false;
alter table profiles add column if not exists address text;
alter table orders add column if not exists courier_fee int not null default 0;
alter table orders add column if not exists distance_km numeric(5,1);

do $$ begin alter type order_status add value if not exists 'accepted'; exception when others then null; end $$;
do $$ begin alter type order_status add value if not exists 'picked_up'; exception when others then null; end $$;

-- الدليفري يشوف المشاوير المتاحة (طلبات جاهزة بدون دليفري)
drop policy if exists orders_courier_pool on orders;
create policy orders_courier_pool on orders for select to authenticated
  using (
    my_role() = 'courier'
    and status in ('preparing', 'accepted')
    and (courier_id is null or courier_id = auth.uid())
  );

-- الدليفري يقبل مشوار: يحسب أجره ويحجزه لنفسه
create or replace function accept_job(p_order uuid) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v orders; v_me profiles; v_fee int;
begin
  select * into v_me from profiles where id = auth.uid();
  if v_me.id is null or v_me.role <> 'courier' then
    return jsonb_build_object('result', 'not_courier');
  end if;
  if not coalesce(v_me.is_approved, false) then
    return jsonb_build_object('result', 'not_approved');
  end if;
  select * into v from orders where id = p_order;
  if v.id is null then return jsonb_build_object('result', 'not_found'); end if;
  if v.courier_id is not null then return jsonb_build_object('result', 'taken'); end if;
  if v.status <> 'preparing' then return jsonb_build_object('result', 'not_available'); end if;
  v_fee := greatest(10, round(coalesce(v.total, 0) * 0.15));
  update orders
     set courier_id = auth.uid(),
         courier_name = coalesce(v_me.name, 'دليفري'),
         status = 'accepted',
         courier_fee = v_fee
   where id = p_order;
  return jsonb_build_object('result', 'accepted', 'courier_fee', v_fee);
end $$;

-- الدليفري يغيّر حالة مشواره: accepted / picked_up / on_the_way / delivered
create or replace function set_job_status(p_order uuid, p_status text) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v orders;
begin
  if p_status not in ('accepted', 'picked_up', 'on_the_way', 'delivered') then
    return jsonb_build_object('result', 'bad_status');
  end if;
  select * into v from orders where id = p_order;
  if v.id is null then return jsonb_build_object('result', 'not_found'); end if;
  if v.courier_id is distinct from auth.uid() then return jsonb_build_object('result', 'not_yours'); end if;
  update orders set status = p_status::order_status where id = p_order;
  return jsonb_build_object('result', 'ok', 'status', p_status);
end $$;

-- الدليفري يسيّب المشوار
create or replace function release_job(p_order uuid) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v orders;
begin
  select * into v from orders where id = p_order;
  if v.id is null then return jsonb_build_object('result', 'not_found'); end if;
  if v.courier_id is distinct from auth.uid() then return jsonb_build_object('result', 'not_yours'); end if;
  if v.status in ('picked_up', 'on_the_way', 'delivered') then
    return jsonb_build_object('result', 'too_late');
  end if;
  update orders set courier_id = null, courier_name = null, courier_fee = 0, status = 'preparing'
   where id = p_order;
  return jsonb_build_object('result', 'released');
end $$;

-- الدليفري يغيّر إتاحته
create or replace function set_availability(p_ok boolean) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update profiles set is_available = p_ok where id = auth.uid();
  return jsonb_build_object('result', 'ok', 'is_available', p_ok);
end $$;

-- صاحب التطبيق يوافق على حساب أو يوقفه
create or replace function approve_account(p_id uuid, p_ok boolean default true) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not is_owner() then return jsonb_build_object('result', 'not_allowed'); end if;
  update profiles set is_approved = p_ok where id = p_id;
  return jsonb_build_object('result', 'ok', 'is_approved', p_ok);
end $$;

revoke execute on function accept_job(uuid) from public;
grant execute on function accept_job(uuid) to authenticated;
revoke execute on function set_job_status(uuid, text) from public;
grant execute on function set_job_status(uuid, text) to authenticated;
revoke execute on function release_job(uuid) from public;
grant execute on function release_job(uuid) to authenticated;
revoke execute on function set_availability(boolean) from public;
grant execute on function set_availability(boolean) to authenticated;
revoke execute on function approve_account(uuid, boolean) from public;
grant execute on function approve_account(uuid, boolean) to authenticated;

-- ============================================================
-- الحساب الثابت: رقم + كلمة سر، الاسم الثلاثي، صورة الدليفري
-- ============================================================
create extension if not exists pgcrypto;

create table if not exists accounts (
  phone         text primary key,
  full_name     text not null,
  password_hash text not null,
  role          text not null default 'customer',
  photo_url     text,
  fails         int not null default 0,
  locked_until  timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
alter table accounts enable row level security;
-- مفيش سياسات على الجدول: الوصول كله عن طريق الدوال تحت (security definer) بس.

alter table profiles add column if not exists phone text;
alter table profiles add column if not exists full_name text;

-- توحيد شكل الرقم المصري: 01xxxxxxxxx
create or replace function norm_phone(p text) returns text
language sql immutable as $$
  with x as (select regexp_replace(coalesce(p, ''), '[\s\-()]', '', 'g') as v)
  select case
    when v like '+20%' then '0' || substr(v, 4)
    when v like '20%' and length(v) = 12 then '0' || substr(v, 3)
    else v
  end from x;
$$;

-- الاسم الثلاثي: ٣ مقاطع على الأقل، حروف عربية أو إنجليزية بس، من غير أرقام أو رموز
create or replace function valid_full_name(p_name text) returns boolean
language sql immutable as $$
  select coalesce(
    length(btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'))) >= 5
    and array_length(regexp_split_to_array(btrim(regexp_replace(p_name, '\s+', ' ', 'g')), ' '), 1) >= 3
    and btrim(regexp_replace(p_name, '\s+', ' ', 'g')) ~ '^[ء-يa-zA-Z ]+$',
    false);
$$;

-- إنشاء حساب جديد (بعد التحقق من الرقم بالكود مرة واحدة)
create or replace function account_register(
  p_phone text, p_name text, p_password text,
  p_role text default 'customer', p_photo text default null
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_phone text; v_name text; v_role text;
begin
  v_phone := norm_phone(p_phone);
  v_name  := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  v_role  := case when p_role in ('customer', 'merchant', 'courier') then p_role else 'customer' end;

  if v_phone is null or v_phone !~ '^01[0-9]{9}$' then
    return jsonb_build_object('result', 'bad_phone');
  end if;
  if not valid_full_name(v_name) then
    return jsonb_build_object('result', 'bad_name');
  end if;
  if coalesce(length(p_password), 0) < 6 then
    return jsonb_build_object('result', 'bad_password');
  end if;
  if exists (select 1 from accounts a where a.phone = v_phone) then
    return jsonb_build_object('result', 'exists');
  end if;

  insert into accounts (phone, full_name, password_hash, role, photo_url)
  values (v_phone, v_name, crypt(p_password, gen_salt('bf', 10)), v_role, nullif(p_photo, ''));

  update profiles p
     set name = v_name,
         phone = v_phone,
         full_name = v_name,
         photo_url = coalesce(nullif(p_photo, ''), p.photo_url)
   where norm_phone(p.phone) = v_phone;

  return jsonb_build_object('result', 'ok', 'name', v_name, 'role', v_role);
end $$;

-- الدخول بالرقم وكلمة السر — من غير كود
create or replace function account_login(p_phone text, p_password text) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_phone text; v accounts;
begin
  v_phone := norm_phone(p_phone);
  select * into v from accounts a where a.phone = v_phone;
  if not found then
    return jsonb_build_object('result', 'not_found');
  end if;
  if v.locked_until is not null and v.locked_until > now() then
    return jsonb_build_object('result', 'locked');
  end if;
  if v.password_hash = crypt(p_password, v.password_hash) then
    update accounts set fails = 0, locked_until = null, updated_at = now() where phone = v_phone;
    return jsonb_build_object('result', 'ok', 'name', v.full_name, 'role', v.role,
                              'photo_url', v.photo_url);
  end if;
  update accounts
     set fails = v.fails + 1,
         locked_until = case when v.fails + 1 >= 5 then now() + interval '5 minutes' else locked_until end,
         updated_at = now()
   where phone = v_phone;
  return jsonb_build_object('result', 'bad_password');
end $$;

-- استعادة/تغيير كلمة السر بعد التحقق من الرقم بالكود
create or replace function account_set_password(p_phone text, p_password text) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_phone text; v accounts;
begin
  v_phone := norm_phone(p_phone);
  if coalesce(length(p_password), 0) < 6 then
    return jsonb_build_object('result', 'bad_password');
  end if;
  select * into v from accounts a where a.phone = v_phone;
  if not found then
    return jsonb_build_object('result', 'not_found');
  end if;
  update accounts
     set password_hash = crypt(p_password, gen_salt('bf', 10)),
         fails = 0, locked_until = null, updated_at = now()
   where phone = v_phone;
  return jsonb_build_object('result', 'ok', 'name', v.full_name);
end $$;

-- هل الحساب مكمّل بياناته؟ (اسم ثلاثي + صورة للدليفري)
create or replace function account_complete(p_phone text) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((
    select valid_full_name(a.full_name)
       and (a.role <> 'courier' or coalesce(a.photo_url, '') <> '')
    from accounts a where a.phone = norm_phone(p_phone)
  ), false);
$$;

-- الدليفري: لازم حساب مكمّل (اسم ثلاثي + صورة) ومرفوع على حسابه
create or replace function courier_ready(p_id uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((
    select valid_full_name(p.name) and coalesce(p.photo_url, '') <> ''
    from profiles p where p.id = p_id
  ), false);
$$;

-- نسخة accept_job المعدّلة: بترفض الدليفري الناقص وبتحفظ صورته على الطلب
create or replace function accept_job(p_order uuid) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v orders; v_me profiles; v_fee int;
begin
  select * into v_me from profiles where id = auth.uid();
  if v_me.id is null or v_me.role <> 'courier' then
    return jsonb_build_object('result', 'not_courier');
  end if;
  if not coalesce(v_me.is_approved, false) then
    return jsonb_build_object('result', 'not_approved');
  end if;
  if not courier_ready(v_me.id) then
    return jsonb_build_object('result', 'incomplete');
  end if;
  select * into v from orders where id = p_order;
  if v.id is null then return jsonb_build_object('result', 'not_found'); end if;
  if v.courier_id is not null then return jsonb_build_object('result', 'taken'); end if;
  if v.status <> 'preparing' then return jsonb_build_object('result', 'not_available'); end if;
  v_fee := greatest(10, round(coalesce(v.total, 0) * 0.15));
  update orders
     set courier_id = auth.uid(),
         courier_name = coalesce(v_me.name, 'دليفري'),
         courier_photo = v_me.photo_url,
         status = 'accepted',
         courier_fee = v_fee
   where id = p_order;
  return jsonb_build_object('result', 'accepted', 'courier_fee', v_fee);
end $$;

revoke execute on function account_register(text, text, text, text, text) from public;
grant execute on function account_register(text, text, text, text, text) to anon, authenticated;
revoke execute on function account_login(text, text) from public;
grant execute on function account_login(text, text) to anon, authenticated;
revoke execute on function account_set_password(text, text) from public;
grant execute on function account_set_password(text, text) to anon, authenticated;
revoke execute on function account_complete(text) from public;
grant execute on function account_complete(text) to anon, authenticated;
revoke execute on function valid_full_name(text) from public;
grant execute on function valid_full_name(text) to anon, authenticated;

-- ============================================================
-- صور الدليفري: بكت تخزين عام للقراءة، والرفع للمسجلين بس
-- ============================================================
insert into storage.buckets (id, name, public)
values ('courier-photos', 'courier-photos', true)
on conflict (id) do update set public = true;

drop policy if exists courier_photos_read on storage.objects;
create policy courier_photos_read on storage.objects
  for select using (bucket_id = 'courier-photos');

drop policy if exists courier_photos_insert on storage.objects;
create policy courier_photos_insert on storage.objects
  for insert to authenticated with check (bucket_id = 'courier-photos');

drop policy if exists courier_photos_update on storage.objects;
create policy courier_photos_update on storage.objects
  for update to authenticated using (bucket_id = 'courier-photos');

-- ============================================================
-- جهاز واحد وحساب واحد + لوحة المالك في تطبيق العميل
-- ============================================================
alter table accounts add column if not exists device_id text;
create unique index if not exists accounts_device_uidx on accounts (device_id)
  where device_id is not null;

-- نفس دالة التسجيل بس بتربط الجهاز، وبترفض جهاز عليه حساب قبل كده
create or replace function account_register(
  p_phone text, p_name text, p_password text,
  p_role text default 'customer', p_photo text default null, p_device text default null
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_phone text; v_name text; v_role text; v_device text;
begin
  v_phone := norm_phone(p_phone);
  v_name  := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  v_role  := case when p_role in ('customer', 'merchant', 'courier') then p_role else 'customer' end;
  v_device := nullif(btrim(coalesce(p_device, '')), '');

  if v_phone is null or v_phone !~ '^01[0-9]{9}$' then
    return jsonb_build_object('result', 'bad_phone');
  end if;
  if not valid_full_name(v_name) then
    return jsonb_build_object('result', 'bad_name');
  end if;
  if coalesce(length(p_password), 0) < 6 then
    return jsonb_build_object('result', 'bad_password');
  end if;
  if exists (select 1 from accounts a where a.phone = v_phone) then
    return jsonb_build_object('result', 'exists');
  end if;
  if v_device is not null and exists (select 1 from accounts a where a.device_id = v_device) then
    return jsonb_build_object('result', 'device_used');
  end if;

  insert into accounts (phone, full_name, password_hash, role, photo_url, device_id)
  values (v_phone, v_name, crypt(p_password, gen_salt('bf', 10)), v_role, nullif(p_photo, ''), v_device);

  update profiles p
     set name = v_name, phone = v_phone, full_name = v_name,
         photo_url = coalesce(nullif(p_photo, ''), p.photo_url)
   where norm_phone(p.phone) = v_phone;

  return jsonb_build_object('result', 'ok', 'name', v_name, 'role', v_role);
end $$;

revoke execute on function account_register(text, text, text, text, text, text) from public;
grant execute on function account_register(text, text, text, text, text, text) to anon, authenticated;

-- المالك يدخل من تطبيق العميل ويشوف كل الطلبات (بعد ما يتأكد بالرقم وكلمة السر)
create or replace function owner_orders(p_phone text, p_password text) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_phone text; v accounts; v_rows jsonb;
begin
  v_phone := norm_phone(p_phone);
  select * into v from accounts a where a.phone = v_phone;
  if not found or v.role <> 'owner' then
    return jsonb_build_object('result', 'not_owner');
  end if;
  if v.locked_until is not null and v.locked_until > now() then
    return jsonb_build_object('result', 'locked');
  end if;
  if v.password_hash <> crypt(p_password, v.password_hash) then
    update accounts
       set fails = v.fails + 1,
           locked_until = case when v.fails + 1 >= 5 then now() + interval '5 minutes' else locked_until end
     where phone = v_phone;
    return jsonb_build_object('result', 'bad_password');
  end if;
  update accounts set fails = 0, locked_until = null where phone = v_phone;

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', o.id, 'code', o.code, 'status', o.status,
           'customer_name', coalesce(o.customer_name, ''), 'phone', coalesce(o.phone, ''),
           'total', o.total, 'courier_name', coalesce(o.courier_name, ''),
           'created_at', o.created_at) order by o.created_at desc), '[]'::jsonb)
    into v_rows
  from (select * from orders order by created_at desc limit 100) o;

  return jsonb_build_object('result', 'ok', 'orders', v_rows);
end $$;

revoke execute on function owner_orders(text, text) from public;
grant execute on function owner_orders(text, text) to anon, authenticated;

-- ملاحظة: ترقية حساب محمود لمالك بتتعمل مرة واحدة بعد ما يسجّل:
-- update accounts set role = 'owner' where phone = '01xxxxxxxxx';
-- update profiles set role = 'owner' where id = (select id from auth.users where email = 'ايميله');
