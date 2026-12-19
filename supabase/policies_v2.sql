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
