-- VINYL DIG COMMUNITY: private video storage and post media reference
alter table public.community_posts
  add column if not exists video_url text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'community-post-videos',
  'community-post-videos',
  false,
  52428800,
  array['video/mp4','video/quicktime','video/webm']::text[]
)
on conflict (id) do update
set public = false,
    file_size_limit = 52428800,
    allowed_mime_types = array['video/mp4','video/quicktime','video/webm']::text[];

drop policy if exists "Community post videos read permitted posts" on storage.objects;
create policy "Community post videos read permitted posts"
on storage.objects for select to authenticated
using (
  bucket_id = 'community-post-videos'
  and (
    (storage.foldername(name))[1] = (select auth.uid())::text
    or exists (
      select 1 from public.community_posts p
      where p.video_url = objects.name
        and (
          p.visibility = 'public'
          or p.user_id = (select auth.uid())
          or (
            p.visibility = 'followers'
            and exists (
              select 1 from public.follows f
              where f.follower_id = (select auth.uid())
                and f.following_id = p.user_id
                and f.status = 'accepted'
            )
          )
        )
    )
  )
);

drop policy if exists "Community post videos upload own folder" on storage.objects;
create policy "Community post videos upload own folder"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'community-post-videos'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists "Community post videos delete own folder" on storage.objects;
create policy "Community post videos delete own folder"
on storage.objects for delete to authenticated
using (
  bucket_id = 'community-post-videos'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);
