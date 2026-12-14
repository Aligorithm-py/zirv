-- ZİRV — Topluluk moderasyonu (App Store Guideline 1.2) ve hesap silme (5.1.1(v)).
-- Supabase > SQL Editor'da bir kez çalıştırılır.

-- Şikayetler: her kullanıcı bir paylaşımı bir kez şikayet edebilir.
create table if not exists public.post_reports (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  reporter_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  reason text not null default 'other' check (char_length(reason) <= 200),
  created_at timestamptz not null default now(),
  unique (post_id, reporter_id)
);

-- Engellemeler.
create table if not exists public.user_blocks (
  blocker_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  blocked_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

alter table public.post_reports enable row level security;
alter table public.user_blocks enable row level security;

drop policy if exists reports_insert on public.post_reports;
create policy reports_insert on public.post_reports for insert to authenticated with check (reporter_id = auth.uid());
drop policy if exists reports_read_own on public.post_reports;
create policy reports_read_own on public.post_reports for select to authenticated using (reporter_id = auth.uid());

drop policy if exists blocks_read_own on public.user_blocks;
create policy blocks_read_own on public.user_blocks for select to authenticated using (blocker_id = auth.uid());
drop policy if exists blocks_insert_own on public.user_blocks;
create policy blocks_insert_own on public.user_blocks for insert to authenticated with check (blocker_id = auth.uid());
drop policy if exists blocks_delete_own on public.user_blocks;
create policy blocks_delete_own on public.user_blocks for delete to authenticated using (blocker_id = auth.uid());

grant select, insert on public.post_reports to authenticated;
grant select, insert, delete on public.user_blocks to authenticated;

-- Toplam şikayet sayısı (RLS'yi aşarak sayar, içerik göstermez).
create or replace function public.post_report_count(pid uuid)
returns integer language sql stable security definer set search_path = public as $$
  select count(*)::int from public.post_reports where post_id = pid;
$$;
revoke all on function public.post_report_count(uuid) from public, anon;
grant execute on function public.post_report_count(uuid) to authenticated;

-- Akış: engellediğim kullanıcılar, şikayet ettiğim paylaşımlar ve
-- 3+ şikayet alan paylaşımlar (moderatör incelemesine kadar) gizlenir.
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
      and not exists (select 1 from public.user_blocks b
                      where b.blocker_id = auth.uid() and b.blocked_id = cm.author_id)
  ), '[]'::json) as comments,
  pr.avatar_url
from public.posts p
join public.profiles pr on pr.id = p.author_id
where not exists (select 1 from public.user_blocks b
                  where b.blocker_id = auth.uid() and b.blocked_id = p.author_id)
  and not exists (select 1 from public.post_reports r
                  where r.post_id = p.id and r.reporter_id = auth.uid())
  and public.post_report_count(p.id) < 3;

grant select on public.community_feed to authenticated;

-- Hesap silme: kullanıcı kendi anonim hesabını ve tüm verisini siler
-- Profil fotoğrafını uygulama önce Storage API ile siler.
-- (profil, paylaşımlar, yorumlar, destekler, şikayetler, engellemeler cascade ile gider).
create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public, auth as $$
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  delete from auth.users where id = auth.uid();
end;
$$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
