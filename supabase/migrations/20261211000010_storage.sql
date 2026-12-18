-- =============================================================================
-- TripMate · 010 · Storage buckets and policies
--
-- All buckets are private. The app downloads with the user's session or
-- creates short-lived signed URLs.
--
--   avatars      <user_id>/<file>              owner writes; trip-mates read
--   trip-covers  <trip_id>/<file>              owner/admins write; viewers read
--   receipts     <trip_id>/<expense_id>/<file> members write; members read
-- =============================================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('avatars', 'avatars', false, 2097152,
   array['image/jpeg', 'image/png', 'image/webp']),
  ('trip-covers', 'trip-covers', false, 5242880,
   array['image/jpeg', 'image/png', 'image/webp']),
  ('receipts', 'receipts', false, 10485760,
   array['image/jpeg', 'image/png', 'image/webp', 'image/heic', 'application/pdf'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- Parse a path segment as a UUID without raising on bad input.
create or replace function private.try_uuid(p_text text)
returns uuid
language plpgsql
immutable
set search_path = ''
as $$
begin
  return p_text::uuid;
exception when others then
  return null;
end;
$$;

-- Is <expense_id> an expense of <trip_id>?
create or replace function private.expense_in_trip(p_expense_id uuid, p_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.expenses
                 where id = p_expense_id and trip_id = p_trip_id);
$$;

grant execute on function private.try_uuid(text), private.expense_in_trip(uuid, uuid)
  to authenticated;

-- -----------------------------------------------------------------------------
-- avatars
-- -----------------------------------------------------------------------------
create policy "avatars: read own and trip-mates'"
  on storage.objects for select to authenticated
  using (bucket_id = 'avatars'
         and private.can_view_profile(private.try_uuid((storage.foldername(name))[1])));

create policy "avatars: upload to own folder"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars'
              and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "avatars: replace own"
  on storage.objects for update to authenticated
  using (bucket_id = 'avatars'
         and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'avatars'
              and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "avatars: delete own"
  on storage.objects for delete to authenticated
  using (bucket_id = 'avatars'
         and (storage.foldername(name))[1] = (select auth.uid())::text);

-- -----------------------------------------------------------------------------
-- trip-covers
-- -----------------------------------------------------------------------------
create policy "trip-covers: read if the trip is visible"
  on storage.objects for select to authenticated
  using (bucket_id = 'trip-covers'
         and private.can_view_trip(private.try_uuid((storage.foldername(name))[1])));

create policy "trip-covers: owner and admins upload"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'trip-covers'
              and private.is_trip_manager(private.try_uuid((storage.foldername(name))[1])));

create policy "trip-covers: owner and admins replace"
  on storage.objects for update to authenticated
  using (bucket_id = 'trip-covers'
         and private.is_trip_manager(private.try_uuid((storage.foldername(name))[1])))
  with check (bucket_id = 'trip-covers'
              and private.is_trip_manager(private.try_uuid((storage.foldername(name))[1])));

create policy "trip-covers: owner and admins delete"
  on storage.objects for delete to authenticated
  using (bucket_id = 'trip-covers'
         and private.is_trip_manager(private.try_uuid((storage.foldername(name))[1])));

-- -----------------------------------------------------------------------------
-- receipts
-- -----------------------------------------------------------------------------
create policy "receipts: trip members read"
  on storage.objects for select to authenticated
  using (bucket_id = 'receipts'
         and private.is_or_was_trip_member(private.try_uuid((storage.foldername(name))[1])));

create policy "receipts: members upload to an expense of an open trip"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'receipts'
              and private.is_trip_member(private.try_uuid((storage.foldername(name))[1]))
              and private.trip_is_open(private.try_uuid((storage.foldername(name))[1]))
              and private.expense_in_trip(
                    private.try_uuid((storage.foldername(name))[2]),
                    private.try_uuid((storage.foldername(name))[1])));

create policy "receipts: expense editors delete"
  on storage.objects for delete to authenticated
  using (bucket_id = 'receipts'
         and private.can_modify_expense(private.try_uuid((storage.foldername(name))[2])));
