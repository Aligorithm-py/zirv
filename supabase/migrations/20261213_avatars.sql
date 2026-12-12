-- ZİRV — profil fotoğrafları (herkese açık / gizli)
alter table public.profiles add column if not exists avatar_url text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 1048576, array['image/jpeg', 'image/png'])
on conflict (id) do nothing;

drop policy if exists "avatars read" on storage.objects;
drop policy if exists "avatars insert own" on storage.objects;
drop policy if exists "avatars update own" on storage.objects;
drop policy if exists "avatars delete own" on storage.objects;

create policy "avatars read" on storage.objects
  for select using (bucket_id = 'avatars');
create policy "avatars insert own" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'avatars' and name = auth.uid()::text || '.jpg');
create policy "avatars update own" on storage.objects
  for update to authenticated
  using (bucket_id = 'avatars' and name = auth.uid()::text || '.jpg');
create policy "avatars delete own" on storage.objects
  for delete to authenticated
  using (bucket_id = 'avatars' and name = auth.uid()::text || '.jpg');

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
  ), '[]'::json) as comments,
  pr.avatar_url
from public.posts p
join public.profiles pr on pr.id = p.author_id;

grant select on public.community_feed to authenticated;
