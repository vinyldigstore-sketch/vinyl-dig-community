alter table public.community_posts
  add column if not exists video_thumbnail_url text;
