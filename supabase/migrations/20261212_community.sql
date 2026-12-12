-- ZİRV Topluluk + Arena: gerçek kullanıcılar, paylaşımlar, yorumlar, destekler.
-- Kimlik: Supabase anonim oturum (Authentication > Sign In / Providers > "Allow anonymous sign-ins" AÇIK olmalı).

create extension if not exists citext;

-- Profiller: kullanıcı adı büyük/küçük harf duyarsız olarak benzersiz.
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username citext not null unique
    check (username ~ '^[a-z0-9]{3,20}$'),
  display_name text not null default 'ZİRV'
    check (char_length(display_name) between 1 and 40),
  xp integer not null default 0 check (xp >= 0 and xp < 10000000),
  streak integer not null default 0 check (streak >= 0 and streak < 100000),
  updated_at timestamptz not null default now()
);

create table if not exists public.posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  tag_tr text not null default 'Hedefim' check (char_length(tag_tr) <= 30),
  tag_en text not null default 'My Goal' check (char_length(tag_en) <= 30),
  content text not null check (char_length(content) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index if not exists posts_created_idx on public.posts (created_at desc);

create table if not exists public.post_comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  author_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  content text not null check (char_length(content) between 1 and 500),
  created_at timestamptz not null default now()
);
create index if not exists post_comments_post_idx on public.post_comments (post_id, created_at);

create table if not exists public.post_cheers (
  post_id uuid not null references public.posts(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

alter table public.profiles enable row level security;
alter table public.posts enable row level security;
alter table public.post_comments enable row level security;
alter table public.post_cheers enable row level security;

-- Herkes (oturum açmış) okuyabilir; herkes yalnızca kendi kaydını yazar/siler.
drop policy if exists profiles_read on public.profiles;
create policy profiles_read on public.profiles for select to authenticated using (true);
drop policy if exists profiles_insert on public.profiles;
create policy profiles_insert on public.profiles for insert to authenticated with check (id = auth.uid());
drop policy if exists profiles_update on public.profiles;
create policy profiles_update on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists posts_read on public.posts;
create policy posts_read on public.posts for select to authenticated using (true);
drop policy if exists posts_insert on public.posts;
create policy posts_insert on public.posts for insert to authenticated with check (author_id = auth.uid());
drop policy if exists posts_delete on public.posts;
create policy posts_delete on public.posts for delete to authenticated using (author_id = auth.uid());

drop policy if exists comments_read on public.post_comments;
create policy comments_read on public.post_comments for select to authenticated using (true);
drop policy if exists comments_insert on public.post_comments;
create policy comments_insert on public.post_comments for insert to authenticated with check (author_id = auth.uid());
drop policy if exists comments_delete on public.post_comments;
create policy comments_delete on public.post_comments for delete to authenticated using (author_id = auth.uid());

drop policy if exists cheers_read on public.post_cheers;
create policy cheers_read on public.post_cheers for select to authenticated using (true);
drop policy if exists cheers_insert on public.post_cheers;
create policy cheers_insert on public.post_cheers for insert to authenticated with check (user_id = auth.uid());
drop policy if exists cheers_delete on public.post_cheers;
create policy cheers_delete on public.post_cheers for delete to authenticated using (user_id = auth.uid());

-- Akış görünümü: paylaşım + yazar + destek sayısı + benim desteğim + yorumlar.
create or replace view public.community_feed
with (security_invoker = true) as
select
  p.id,
  p.author_id,
  pr.username,
  pr.display_name,
  pr.xp,
  pr.streak,
  p.tag_tr,
  p.tag_en,
  p.content,
  p.created_at,
  (select count(*) from public.post_cheers c where c.post_id = p.id)::int as cheers,
  exists (select 1 from public.post_cheers c where c.post_id = p.id and c.user_id = auth.uid()) as cheered_by_me,
  coalesce((
    select json_agg(json_build_object(
      'author', cpr.display_name,
      'username', cpr.username,
      'text', cm.content,
      'created_at', cm.created_at
    ) order by cm.created_at)
    from public.post_comments cm
    join public.profiles cpr on cpr.id = cm.author_id
    where cm.post_id = p.id
  ), '[]'::json) as comments
from public.posts p
join public.profiles pr on pr.id = p.author_id;

grant select on public.community_feed to authenticated;
grant select, insert, update on public.profiles to authenticated;
grant select, insert, delete on public.posts, public.post_comments, public.post_cheers to authenticated;
