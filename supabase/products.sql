-- Midzi product manager: products table, photo storage, and the 8 starting products.
create table if not exists public.products (
  id text primary key check (id ~ '^[a-z0-9][a-z0-9-]{1,60}$'),
  cat text not null check (cat in ('car','home-safety','comfort')),
  name text not null check (length(name) between 2 and 120),
  price numeric(10,2) not null check (price >= 0),
  lead text not null default '',
  feats text[] not null default '{}',
  card_feats text[] not null default '{}',
  box text[] not null default '{}',
  usage text not null default '',
  specs jsonb not null default '[]',
  images text[] not null default '{}',
  color text not null default '#eef0f4' check (color ~ '^#[0-9a-fA-F]{6}$'),
  popular int,  -- position in the Popular gallery; empty means not shown there
  popular_photo text,
  active boolean not null default true,
  sort int not null default 100,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create or replace function public.products_touch() returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end $$;
drop trigger if exists products_touch on public.products;
create trigger products_touch before update on public.products for each row execute function public.products_touch();

alter table public.products enable row level security;
drop policy if exists products_read on public.products;
create policy products_read on public.products for select to anon, authenticated using (active or public.is_admin());
drop policy if exists products_admin_ins on public.products;
create policy products_admin_ins on public.products for insert to authenticated with check (public.is_admin());
drop policy if exists products_admin_upd on public.products;
create policy products_admin_upd on public.products for update to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists products_admin_del on public.products;
create policy products_admin_del on public.products for delete to authenticated using (public.is_admin());
grant select on public.products to anon, authenticated;
grant insert, update, delete on public.products to authenticated;

-- Photo storage: public to read, only admins can add or remove. 5 MB per file.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('products', 'products', true, 5242880, array['image/webp','image/jpeg','image/png'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists products_img_read on storage.objects;
create policy products_img_read on storage.objects for select to authenticated using (bucket_id = 'products' and public.is_admin());
drop policy if exists products_img_ins on storage.objects;
create policy products_img_ins on storage.objects for insert to authenticated with check (bucket_id = 'products' and public.is_admin());
drop policy if exists products_img_upd on storage.objects;
create policy products_img_upd on storage.objects for update to authenticated using (bucket_id = 'products' and public.is_admin());
drop policy if exists products_img_del on storage.objects;
create policy products_img_del on storage.objects for delete to authenticated using (bucket_id = 'products' and public.is_admin());

-- The 8 products as they are on the store today (kept if already there).
insert into public.products (id,cat,name,price,lead,feats,card_feats,box,usage,specs,images,color,popular,popular_photo,active,sort) values
('emergency-kit','car','Portable tyre inflator and jump starter',890,'Everything for a flat battery or a soft tyre, packed in one hard carry case that lives in your boot.',array['Jump starter that doubles as a power bank for phones and small devices','12V tyre compressor with a pressure gauge, plugs into the car socket','LED torch with red and blue warning light, plus a compass','Moulded hard case with fitted foam to keep every piece in place']::text[],array['Jump starter and power bank','12V tyre compressor with gauge']::text[],array['Jump starter power bank','12V tyre compressor','Battery clamps (red and black)','Wall charger and car charger','Hard carry case']::text[],'Charge the jump starter fully before you store it, then top it up every few months. Run the compressor in short bursts of no more than about 10 minutes, then let it cool.','[["4 in 1","functions"],["12V","tyre inflator"],["1 case","everything inside"]]'::jsonb,array['img/cut/kit-case.webp','img/cut/kit-open.webp']::text[],'#0d1324',1,'img/kit-open.jpg',true,10),
('jump-starter','car','Portable jump starter',589,'A compact jump starter that gets your car going without a second car, and charges your phone on the side.',array['Starts a car with a flat battery, no second car needed','USB outputs to charge phones and small devices','Built-in LED torch with warning light modes','Comes with a soft zip pouch for the glovebox']::text[],array['Starts a car with no second car','USB outputs and LED torch']::text[],array['Jump starter power bank','Battery clamps','Charger and USB cable','Zip carry pouch']::text[],'Charge it fully before you store it and top it up every few months. Connect the red clamp to positive and the black clamp to negative before switching on.','[["Car","start"],["USB","power bank"],["LED","torch"]]'::jsonb,array['img/cut/jump-starter.webp','img/cut/jump-pouch.webp']::text[],'#fbd3b8',5,'img/jump-pouch.jpg',true,20),
('fire-blanket','home-safety','Fire blanket',99,'A glass-fibre blanket that smothers small kitchen fires. Hang it near the cooker and pull the tapes when you need it.',array['Made from glass fibre','Pull tapes for a fast, one-motion release','Wall-hanging pouch with a metal eyelet','Printed step-by-step instructions on the front']::text[],array['Glass fibre, smothers small fires','Pull tapes for fast release']::text[],array['Fire blanket in its pouch']::text[],'Hang it on a wall near the kitchen exit, not right above the cooker. After use, leave it in place until everything has cooled. Ask us on WhatsApp about available sizes.','[["Glass","fibre"],["Pull","tapes"],["Wall","pouch"]]'::jsonb,array['img/cut/fire-blanket.webp']::text[],'#f8c9c4',2,'img/fire-blanket.jpg',true,30),
('corner-guards','home-safety','Clear corner guards, pack of 10',20,'Soft, clear guards that take the edge off tables and shelves while keeping your furniture on show.',array['Clear finish that blends with any furniture','Self-adhesive backing, no tools needed','Mix of shapes for round, pointed and square corners','Comes in a red drawstring gift pouch']::text[],array['Clear finish, pack of 10','Self-adhesive, no tools needed']::text[],array['10 corner guards','Drawstring pouch']::text[],'Clean and dry the corner first, peel the backing and press firmly for 30 seconds. Leave for a few hours before little hands test it.','[["10","pieces"],["Clear","finish"],["Self","adhesive"]]'::jsonb,array['img/cut/guards-3.webp']::text[],'#cfe3f7',4,'img/guards-3.jpg',true,40),
('car-headrest','comfort','Car headrest',89,'A curved neck pillow that straps to your car headrest and supports your neck on long drives and in traffic.',array['Curved shape cradles the back of the neck','Strap fits most car headrests','Soft-touch fabric in brown and navy']::text[],array['Curved shape supports the neck','Strap fits most headrests']::text[],array['Neck pillow']::text[],'Adjust the strap so the pillow sits just below your head.','[["Neck","support"],["Strap","fit"]]'::jsonb,array['img/cut/car-headrest.webp']::text[],'#e4dcf7',null,null,true,50),
('lumbar-support','comfort','Car lumbar support',109,'A shaped back cushion that fills the gap between your lower back and the seat, for a more comfortable drive.',array['Supports the curve of the lower back','Strap holds it in place on the seat','Soft-touch brown fabric','Works in cars, office chairs and sofas']::text[],array['Supports the lower back','Strap holds it on the seat']::text[],array['Lumbar cushion']::text[],'Strap it to the seat so the cushion sits in the curve of your lower back.','[["Lower","back"],["Strap","fit"]]'::jsonb,array['img/cut/lumbar-support.webp']::text[],'#f6e3a6',null,null,true,60),
('seat-pillows','comfort','Car lumbar support and headrest',133,'The neck pillow and the back cushion together, so your neck and lower back are both supported on every drive.',array['Curved neck pillow fits around the headrest','Back cushion supports the lower back','Matching brown and navy soft-touch fabric','Costs less than buying the two separately']::text[],array['Neck pillow and back cushion','Matching soft-touch fabric']::text[],array['Neck pillow','Lumbar cushion']::text[],'Adjust the straps so the neck pillow sits just below your head and the back cushion sits in the curve of your lower back.','[["2","pieces"],["Neck","+ back"],["Soft","fabric"]]'::jsonb,array['img/cut/pillows.webp','img/cut/car-headrest.webp','img/cut/lumbar-support.webp']::text[],'#ffd9b0',3,'img/pillows.jpg',true,70),
('door-sill-protector','car','Door sill protector bar',38,'A clear protective strip for your car door sills that guards the paint against scuffs and scratches from shoes and bags.',array['Clear finish keeps the paint colour on show','Self-adhesive, no tools needed','Cut to fit your door sills']::text[],array['Guards sills against scuffs','Clear, self-adhesive strip']::text[],array['1 roll of clear protector strip']::text[],'Clean and dry the sill first, then press the strip on from one end to the other to keep out air bubbles.','[["Clear","finish"],["Self","adhesive"]]'::jsonb,array['img/cut/tape.webp']::text[],'#dfe3ea',null,null,true,80)
on conflict (id) do nothing;
