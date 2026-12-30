create table if not exists public.community_stories (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  video_path text not null unique,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '24 hours'),
  constraint community_stories_expiry_window check (expires_at > created_at and expires_at <= created_at + interval '24 hours')
);
create index if not exists community_stories_user_expiry_idx on public.community_stories (user_id, expires_at desc);
create index if not exists community_stories_expiry_idx on public.community_stories (expires_at);
create table if not exists public.community_story_views (
  story_id uuid not null references public.community_stories(id) on delete cascade,
  viewer_id uuid not null references auth.users(id) on delete cascade,
  viewed_at timestamptz not null default now(),
  primary key (story_id, viewer_id)
);
alter table public.community_stories enable row level security;
alter table public.community_story_views enable row level security;
drop policy if exists "Users can view visible active community stories" on public.community_stories;
create policy "Users can view visible active community stories" on public.community_stories for select to authenticated
using (expires_at > now() and (
  user_id = (select auth.uid())
  or exists (select 1 from public.profiles p where p.id = community_stories.user_id and p.is_public = true)
  or exists (select 1 from public.follows f where f.follower_id = (select auth.uid()) and f.following_id = community_stories.user_id and f.status = 'accepted')
));
drop policy if exists "Users can create own community stories" on public.community_stories;
create policy "Users can create own community stories" on public.community_stories for insert to authenticated
with check (user_id = (select auth.uid()) and expires_at > now() and expires_at <= created_at + interval '24 hours');
drop policy if exists "Users can delete own community stories" on public.community_stories;
create policy "Users can delete own community stories" on public.community_stories for delete to authenticated using (user_id = (select auth.uid()));
drop policy if exists "Users can view own story views" on public.community_story_views;
create policy "Users can view own story views" on public.community_story_views for select to authenticated using (viewer_id = (select auth.uid()));
drop policy if exists "Users can mark visible stories as viewed" on public.community_story_views;
create policy "Users can mark visible stories as viewed" on public.community_story_views for insert to authenticated
with check (viewer_id = (select auth.uid()) and exists (select 1 from public.community_stories s where s.id = community_story_views.story_id and s.expires_at > now()));
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('community-stories','community-stories',false,104857600,array['video/mp4','video/quicktime','video/webm'])
on conflict (id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists "Community stories upload own folder" on storage.objects;
create policy "Community stories upload own folder" on storage.objects for insert to authenticated
with check (bucket_id='community-stories' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "Community stories read active visible stories" on storage.objects;
create policy "Community stories read active visible stories" on storage.objects for select to authenticated
using (bucket_id='community-stories' and exists (select 1 from public.community_stories s where s.video_path=objects.name and s.expires_at>now()));
drop policy if exists "Community stories delete own folder" on storage.objects;
create policy "Community stories delete own folder" on storage.objects for delete to authenticated
using (bucket_id='community-stories' and (storage.foldername(name))[1]=(select auth.uid())::text);
grant select,insert,delete on public.community_stories to authenticated;
grant select,insert on public.community_story_views to authenticated;
