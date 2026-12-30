-- Midzi Supplies affiliate program: tables, rules and functions.
-- Run once in the Supabase SQL editor. Safe to run again.

create extension if not exists pgcrypto;

-- One row of settings. The admin can change the commission rate.
create table if not exists public.settings (
  id int primary key default 1 check (id = 1),
  commission_rate numeric(5,2) not null default 10 check (commission_rate >= 0 and commission_rate <= 100),
  updated_at timestamptz not null default now()
);
insert into public.settings (id) values (1) on conflict (id) do nothing;

create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);

create table if not exists public.affiliates (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null check (char_length(full_name) between 2 and 80),
  phone text not null check (char_length(phone) between 7 and 20),
  momo_number text check (momo_number is null or char_length(momo_number) <= 20),
  email text,
  code text not null unique,
  status text not null default 'pending' check (status in ('pending','approved','suspended')),
  created_at timestamptz not null default now(),
  approved_at timestamptz
);

create table if not exists public.clicks (
  id bigint generated always as identity primary key,
  code text not null,
  product_id text,
  created_at timestamptz not null default now()
);
create index if not exists clicks_code_idx on public.clicks(code);

create table if not exists public.sales (
  id bigint generated always as identity primary key,
  affiliate_id uuid not null references public.affiliates(id) on delete restrict,
  code text not null,
  customer text check (customer is null or char_length(customer) <= 120),
  items text not null check (char_length(items) between 1 and 500),
  amount numeric(12,2) not null check (amount > 0),
  status text not null default 'pending' check (status in ('pending','paid','cancelled')),
  commission_rate numeric(5,2),
  commission numeric(12,2) not null default 0,
  commission_paid boolean not null default false,
  commission_paid_at timestamptz,
  created_at timestamptz not null default now(),
  paid_at timestamptz
);
create index if not exists sales_affiliate_idx on public.sales(affiliate_id);

-- Helpers ---------------------------------------------------------------

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

-- New affiliate: own id, fresh code, always pending.
create or replace function public.affiliates_before_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare c text;
begin
  if not public.is_admin() then
    new.id := auth.uid();
  end if;
  if new.id is null then raise exception 'not signed in'; end if;
  loop
    c := 'MZ' || upper(substr(md5(gen_random_uuid()::text), 1, 6));
    exit when not exists (select 1 from public.affiliates where code = c);
  end loop;
  new.code := c;
  new.status := 'pending';
  new.approved_at := null;
  new.created_at := now();
  select email into new.email from auth.users where id = new.id;
  return new;
end $$;
drop trigger if exists affiliates_bi on public.affiliates;
create trigger affiliates_bi before insert on public.affiliates
  for each row execute function public.affiliates_before_insert();

-- Affiliates may edit their name and numbers only; the admin sets status.
create or replace function public.affiliates_before_update() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.id := old.id; new.code := old.code; new.email := old.email; new.created_at := old.created_at;
  if not public.is_admin() then
    new.status := old.status; new.approved_at := old.approved_at;
  elsif new.status = 'approved' and old.status <> 'approved' then
    new.approved_at := now();
  end if;
  return new;
end $$;
drop trigger if exists affiliates_bu on public.affiliates;
create trigger affiliates_bu before update on public.affiliates
  for each row execute function public.affiliates_before_update();

-- Sales: commission is worked out when the admin marks a sale paid.
create or replace function public.sales_before_write() returns trigger
language plpgsql security definer set search_path = public as $$
declare rate numeric;
begin
  select code into new.code from public.affiliates where id = new.affiliate_id;
  if new.code is null then raise exception 'unknown affiliate'; end if;
  if new.status = 'paid' then
    if tg_op = 'INSERT' or old.status <> 'paid' or old.amount <> new.amount then
      select commission_rate into rate from public.settings where id = 1;
      new.commission_rate := rate;
      new.commission := round(new.amount * rate / 100, 2);
      new.paid_at := coalesce(case when tg_op = 'UPDATE' and old.status = 'paid' then old.paid_at end, now());
    end if;
  else
    new.commission := 0; new.commission_rate := null; new.paid_at := null;
    new.commission_paid := false;
  end if;
  if new.commission_paid and (tg_op = 'INSERT' or not old.commission_paid) then
    new.commission_paid_at := now();
  elsif not new.commission_paid then
    new.commission_paid_at := null;
  end if;
  return new;
end $$;
drop trigger if exists sales_bw on public.sales;
create trigger sales_bw before insert or update on public.sales
  for each row execute function public.sales_before_write();

-- Store visitors log a click on an approved affiliate's link.
create or replace function public.track_click(p_code text, p_product text default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_code is null or p_code !~ '^[A-Z0-9]{4,12}$' then return; end if;
  if p_product is not null and p_product !~ '^[a-z0-9-]{1,40}$' then p_product := null; end if;
  if exists (select 1 from public.affiliates where code = p_code and status = 'approved') then
    insert into public.clicks (code, product_id) values (p_code, p_product);
  end if;
end $$;

-- Rules (row level security) ---------------------------------------------

alter table public.settings enable row level security;
alter table public.admins enable row level security;
alter table public.affiliates enable row level security;
alter table public.clicks enable row level security;
alter table public.sales enable row level security;

drop policy if exists settings_read on public.settings;
create policy settings_read on public.settings for select using (true);
drop policy if exists settings_admin on public.settings;
create policy settings_admin on public.settings for update using (public.is_admin()) with check (public.is_admin());

drop policy if exists admins_self on public.admins;
create policy admins_self on public.admins for select using (user_id = auth.uid());

drop policy if exists aff_read on public.affiliates;
create policy aff_read on public.affiliates for select using (id = auth.uid() or public.is_admin());
drop policy if exists aff_insert on public.affiliates;
create policy aff_insert on public.affiliates for insert with check (auth.uid() is not null);
drop policy if exists aff_update on public.affiliates;
create policy aff_update on public.affiliates for update using (id = auth.uid() or public.is_admin());

drop policy if exists clicks_read on public.clicks;
create policy clicks_read on public.clicks for select
  using (public.is_admin() or code = (select code from public.affiliates where id = auth.uid()));

drop policy if exists sales_read on public.sales;
create policy sales_read on public.sales for select using (affiliate_id = auth.uid() or public.is_admin());
drop policy if exists sales_admin_ins on public.sales;
create policy sales_admin_ins on public.sales for insert with check (public.is_admin());
drop policy if exists sales_admin_upd on public.sales;
create policy sales_admin_upd on public.sales for update using (public.is_admin());

grant execute on function public.track_click(text, text) to anon, authenticated;
grant execute on function public.is_admin() to anon, authenticated;

-- Table access for the website (newer Supabase projects grant nothing by default;
-- the rules above still decide which rows each person can see or change).
grant usage on schema public to anon, authenticated;
grant select on public.settings to anon, authenticated;
grant update on public.settings to authenticated;
grant select on public.admins to authenticated;
grant select, insert, update on public.affiliates to authenticated;
grant select on public.clicks to authenticated;
grant select, insert, update on public.sales to authenticated;
grant usage on all sequences in schema public to authenticated;
