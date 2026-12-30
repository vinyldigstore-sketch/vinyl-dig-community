drop policy if exists "Users can create own community stories" on public.community_stories;
create policy "Users can create own community stories"
on public.community_stories for insert to authenticated
with check (
  user_id = (select auth.uid())
  and created_at <= now()
  and created_at >= now() - interval '1 minute'
  and expires_at > now()
  and expires_at <= now() + interval '24 hours'
  and expires_at <= created_at + interval '24 hours'
);
