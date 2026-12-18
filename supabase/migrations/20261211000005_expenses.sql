-- =============================================================================
-- TripMate · 005 · Expenses, splits and receipts
--
-- Money is NUMERIC(12,2). Clients never write these tables directly:
-- create_expense / update_expense / delete_expense validate the input and
-- write the expense and all of its splits in one transaction. A deferred
-- constraint trigger additionally guarantees, at COMMIT, that every expense's
-- splits add up exactly to its amount, whoever wrote them.
-- =============================================================================

create table public.expenses (
  id             uuid primary key default gen_random_uuid(),
  trip_id        uuid not null references public.trips (id) on delete cascade,
  title          text not null check (char_length(btrim(title)) between 1 and 80),
  amount         numeric(12, 2) not null check (amount > 0),
  currency       char(3) not null default 'BDT' check (currency ~ '^[A-Z]{3}$'),
  category       public.expense_category not null default 'other',
  paid_by        uuid not null,
  expense_date   date not null,
  split_method   public.split_method not null default 'equal',
  notes          text not null default '' check (char_length(notes) <= 1000),
  created_by     uuid default auth.uid() references public.profiles (id) on delete set null,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  constraint expenses_id_trip_key unique (id, trip_id),
  -- The payer must be (or have been) a member of the same trip.
  constraint expenses_payer_fk foreign key (trip_id, paid_by)
    references public.trip_members (trip_id, user_id)
);

create index expenses_trip_date_idx on public.expenses (trip_id, expense_date desc);
create index expenses_paid_by_idx on public.expenses (paid_by);
create index expenses_created_by_idx on public.expenses (created_by);

create trigger expenses_set_updated_at
  before update on public.expenses
  for each row execute function private.set_updated_at();

create table public.expense_splits (
  expense_id     uuid not null,
  trip_id        uuid not null,
  user_id        uuid not null,
  share_amount   numeric(12, 2) not null check (share_amount >= 0),
  -- Only for percentage splits: the percentage the user entered.
  share_percent  numeric(6, 3) check (share_percent between 0 and 100),
  primary key (expense_id, user_id),
  constraint expense_splits_expense_fk foreign key (expense_id, trip_id)
    references public.expenses (id, trip_id) on delete cascade,
  -- Participants must be (or have been) members of the same trip.
  constraint expense_splits_member_fk foreign key (trip_id, user_id)
    references public.trip_members (trip_id, user_id)
);

create index expense_splits_trip_user_idx on public.expense_splits (trip_id, user_id);

-- Receipt files live in the private `receipts` storage bucket at
--   <trip_id>/<expense_id>/<file name>
-- This table holds their metadata.
create table public.expense_receipts (
  id            uuid primary key default gen_random_uuid(),
  expense_id    uuid not null,
  trip_id       uuid not null,
  storage_path  text not null unique,
  file_name     text not null check (char_length(file_name) between 1 and 200),
  content_type  text not null
                check (content_type in ('image/jpeg', 'image/png', 'image/webp',
                                        'image/heic', 'application/pdf')),
  size_bytes    integer not null check (size_bytes between 1 and 10485760),
  uploaded_by   uuid default auth.uid() references public.profiles (id) on delete set null,
  created_at    timestamptz not null default now(),
  constraint expense_receipts_expense_fk foreign key (expense_id, trip_id)
    references public.expenses (id, trip_id) on delete cascade,
  constraint expense_receipts_path_matches check (
    storage_path like trip_id::text || '/' || expense_id::text || '/%')
);

create index expense_receipts_expense_idx on public.expense_receipts (expense_id);

-- -----------------------------------------------------------------------------
-- Consistency: splits must add up to the amount (checked at COMMIT)
-- -----------------------------------------------------------------------------
create or replace function private.check_expense_split_total()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_expense_id uuid;
  v_amount     numeric;
  v_sum        numeric;
  v_count      integer;
begin
  if tg_table_name = 'expenses' then
    v_expense_id := (to_jsonb(new) ->> 'id')::uuid;
  elsif tg_op = 'DELETE' then
    v_expense_id := (to_jsonb(old) ->> 'expense_id')::uuid;
  else
    v_expense_id := (to_jsonb(new) ->> 'expense_id')::uuid;
  end if;

  select amount into v_amount from public.expenses where id = v_expense_id;
  if not found then
    return null; -- the expense itself was deleted
  end if;

  select coalesce(sum(share_amount), 0), count(*) into v_sum, v_count
  from public.expense_splits where expense_id = v_expense_id;

  if v_count = 0 then
    raise exception 'Expense % has no participants', v_expense_id
      using errcode = '23514';
  end if;
  if v_sum <> v_amount then
    raise exception 'Expense % splits add up to %, expected %', v_expense_id, v_sum, v_amount
      using errcode = '23514';
  end if;
  return null;
end;
$$;

create constraint trigger expenses_split_total
  after insert or update of amount on public.expenses
  deferrable initially deferred
  for each row execute function private.check_expense_split_total();

create constraint trigger expense_splits_total
  after insert or update or delete on public.expense_splits
  deferrable initially deferred
  for each row execute function private.check_expense_split_total();

-- Expenses can't move between trips; creator and creation time are fixed.
create or replace function private.guard_expense_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.trip_id <> old.trip_id then
    raise exception 'Expenses cannot move to another trip' using errcode = 'P0001';
  end if;
  new.created_by := old.created_by;
  new.created_at := old.created_at;
  return new;
end;
$$;

create trigger expenses_guard_update
  before update on public.expenses
  for each row execute function private.guard_expense_update();

-- -----------------------------------------------------------------------------
-- Split calculation (same rules as the app's SplitCalculator)
--   equal      : amount / n; leftover paisa go to the first participants
--   custom     : each {"user_id", "amount"}; must add up exactly
--   percentage : each {"user_id", "percent"}; must total 100; the
--                largest-remainder method makes the shares add up exactly
-- p_splits is a JSON array; its order is the participant order.
-- -----------------------------------------------------------------------------
-- Parse the JSON participant list (array order = participant order).
create or replace function private.parse_split_input(p_splits jsonb)
returns table (ord integer, uid uuid, amt numeric, pct numeric)
language sql
immutable
set search_path = ''
as $$
  select e.ord::integer,
         (e.val ->> 'user_id')::uuid,
         (e.val ->> 'amount')::numeric,
         (e.val ->> 'percent')::numeric
  from jsonb_array_elements(p_splits) with ordinality as e(val, ord);
$$;

create or replace function private.compute_splits(
  p_amount numeric, p_method public.split_method, p_splits jsonb)
returns table (user_id uuid, share_amount numeric, share_percent numeric)
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_cents      bigint;
  v_n          integer;
  v_distinct   integer;
  v_null_ids   integer;
  v_amt_sum    numeric;
  v_pct_sum    numeric;
  v_bad_amt    boolean;
  v_bad_pct    boolean;
begin
  if p_amount is null or p_amount <= 0 or p_amount <> round(p_amount, 2) then
    raise exception 'Enter an amount greater than zero with at most 2 decimals'
      using errcode = 'P0001';
  end if;
  if p_splits is null or jsonb_typeof(p_splits) <> 'array' or jsonb_array_length(p_splits) = 0 then
    raise exception 'Choose at least one participant' using errcode = 'P0001';
  end if;
  v_cents := (p_amount * 100)::bigint;

  begin
    select count(*), count(distinct i.uid), count(*) filter (where i.uid is null),
           sum(i.amt), sum(i.pct),
           coalesce(bool_or(i.amt is null or i.amt < 0 or i.amt <> round(i.amt, 2)), true),
           coalesce(bool_or(i.pct is null or i.pct < 0 or i.pct > 100), true)
    into v_n, v_distinct, v_null_ids, v_amt_sum, v_pct_sum, v_bad_amt, v_bad_pct
    from private.parse_split_input(p_splits) i;
  exception when invalid_text_representation then
    raise exception 'Invalid participant data' using errcode = 'P0001';
  end;

  if v_null_ids > 0 then
    raise exception 'Each participant needs a user_id' using errcode = 'P0001';
  end if;
  if v_distinct <> v_n then
    raise exception 'A participant is listed twice' using errcode = 'P0001';
  end if;

  if p_method = 'equal' then
    -- Leftover paisa go to the first participants.
    return query
      select i.uid,
             ((v_cents / v_n + case when i.ord <= v_cents % v_n then 1 else 0 end)::numeric / 100)
               ::numeric(12, 2),
             null::numeric
      from private.parse_split_input(p_splits) i
      order by i.ord;

  elsif p_method = 'custom' then
    if v_bad_amt then
      raise exception 'Each share needs an amount of zero or more with at most 2 decimals'
        using errcode = 'P0001';
    end if;
    if v_amt_sum <> p_amount then
      raise exception 'Shares add up to %, but the expense is %', v_amt_sum, p_amount
        using errcode = 'P0001';
    end if;
    return query
      select i.uid, i.amt::numeric(12, 2), null::numeric
      from private.parse_split_input(p_splits) i
      order by i.ord;

  else -- percentage: largest-remainder method
    if v_bad_pct then
      raise exception 'Each share needs a percentage between 0 and 100' using errcode = 'P0001';
    end if;
    if abs(v_pct_sum - 100) > 0.01 then
      raise exception 'Percentages add up to %, they must total 100', round(v_pct_sum, 2)
        using errcode = 'P0001';
    end if;
    return query
      with base as (
        select i.ord, i.uid, i.pct,
               floor(v_cents * i.pct / v_pct_sum)::bigint as cents,
               v_cents * i.pct / v_pct_sum - floor(v_cents * i.pct / v_pct_sum) as frac
        from private.parse_split_input(p_splits) i),
      ranked as (
        select b.*, row_number() over (order by b.frac desc, b.ord) as rn,
               v_cents - sum(b.cents) over () as leftover
        from base b)
      select r.uid,
             ((r.cents + case when r.rn <= r.leftover then 1 else 0 end)::numeric / 100)
               ::numeric(12, 2),
             r.pct
      from ranked r
      order by r.ord;
  end if;
end;
$$;

-- -----------------------------------------------------------------------------
-- Authorization helpers
-- -----------------------------------------------------------------------------
create or replace function private.assert_can_add_expense(p_trip_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_role public.trip_role := private.member_role(p_trip_id);
  v_trip public.trips;
begin
  select * into v_trip from public.trips where id = p_trip_id;
  if v_role is null then
    raise exception 'Only trip members can add expenses' using errcode = '42501';
  end if;
  if v_role = 'member' and not v_trip.member_can_add_expenses then
    raise exception 'Only the owner or an admin can add expenses to this trip'
      using errcode = '42501';
  end if;
  if v_trip.archived_at is not null then
    raise exception 'This trip is archived' using errcode = 'P0001';
  end if;
end;
$$;

create or replace function private.can_modify_expense(p_expense_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select t.archived_at is null and (
             private.member_role(e.trip_id) in ('owner', 'admin')
          or (e.created_by = auth.uid()
              and private.member_role(e.trip_id) = 'member'
              and t.member_can_edit_own_expenses))
    from public.expenses e
    join public.trips t on t.id = e.trip_id
    where e.id = p_expense_id), false);
$$;

grant execute on function private.can_modify_expense(uuid) to authenticated;

create or replace function private.assert_active_participants(
  p_trip_id uuid, p_paid_by uuid, p_user_ids uuid[])
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.trip_members
                 where trip_id = p_trip_id and user_id = p_paid_by and status = 'active') then
    raise exception 'The payer must be an active member of this trip' using errcode = 'P0001';
  end if;
  if exists (select 1 from unnest(p_user_ids) as u(id)
             where not exists (select 1 from public.trip_members m
                               where m.trip_id = p_trip_id and m.user_id = u.id
                                 and m.status = 'active')) then
    raise exception 'Every participant must be an active member of this trip'
      using errcode = 'P0001';
  end if;
end;
$$;

-- Notify everyone who shares an expense (defined in the notifications migration).
-- Declared here as a no-op so this migration is self-contained.
create or replace function private.notify_expense_participants(
  p_expense_id uuid, p_action text)
returns void
language plpgsql
security definer
set search_path = ''
as $$ begin end; $$;

-- -----------------------------------------------------------------------------
-- API
-- -----------------------------------------------------------------------------
create or replace function public.create_expense(
  p_trip_id      uuid,
  p_title        text,
  p_amount       numeric,
  p_paid_by      uuid,
  p_expense_date date,
  p_split_method public.split_method,
  p_splits       jsonb,
  p_category     public.expense_category default 'other',
  p_notes        text default '')
returns public.expenses
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid    uuid := private.require_uid();
  v_row    public.expenses;
  v_splits jsonb;
begin
  perform private.assert_can_add_expense(p_trip_id);

  select jsonb_agg(to_jsonb(c)) into v_splits
  from private.compute_splits(p_amount, p_split_method, p_splits) c;

  perform private.assert_active_participants(
    p_trip_id, p_paid_by, (select array_agg((x ->> 'user_id')::uuid) from jsonb_array_elements(v_splits) x));

  insert into public.expenses
    (trip_id, title, amount, category, paid_by, expense_date, split_method, notes,
     created_by, currency)
  select p_trip_id, btrim(p_title), p_amount, p_category, p_paid_by, p_expense_date,
         p_split_method, coalesce(p_notes, ''), v_uid, t.currency
  from public.trips t where t.id = p_trip_id
  returning * into v_row;

  insert into public.expense_splits (expense_id, trip_id, user_id, share_amount, share_percent)
  select v_row.id, p_trip_id, (x ->> 'user_id')::uuid, (x ->> 'share_amount')::numeric,
         (x ->> 'share_percent')::numeric
  from jsonb_array_elements(v_splits) x;

  perform private.notify_expense_participants(v_row.id, 'added');
  return v_row;
end;
$$;

create or replace function public.update_expense(
  p_expense_id   uuid,
  p_title        text,
  p_amount       numeric,
  p_paid_by      uuid,
  p_expense_date date,
  p_split_method public.split_method,
  p_splits       jsonb,
  p_category     public.expense_category default 'other',
  p_notes        text default '')
returns public.expenses
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row    public.expenses;
  v_splits jsonb;
begin
  perform private.require_uid();
  select * into v_row from public.expenses where id = p_expense_id for update;
  if v_row.id is null or not private.can_modify_expense(p_expense_id) then
    raise exception 'Expense not found or you cannot edit it' using errcode = '42501';
  end if;

  select jsonb_agg(to_jsonb(c)) into v_splits
  from private.compute_splits(p_amount, p_split_method, p_splits) c;

  perform private.assert_active_participants(
    v_row.trip_id, p_paid_by, (select array_agg((x ->> 'user_id')::uuid) from jsonb_array_elements(v_splits) x));

  update public.expenses
  set title = btrim(p_title), amount = p_amount, category = p_category,
      paid_by = p_paid_by, expense_date = p_expense_date,
      split_method = p_split_method, notes = coalesce(p_notes, '')
  where id = p_expense_id
  returning * into v_row;

  delete from public.expense_splits where expense_id = p_expense_id;
  insert into public.expense_splits (expense_id, trip_id, user_id, share_amount, share_percent)
  select p_expense_id, v_row.trip_id, (x ->> 'user_id')::uuid, (x ->> 'share_amount')::numeric,
         (x ->> 'share_percent')::numeric
  from jsonb_array_elements(v_splits) x;

  perform private.notify_expense_participants(v_row.id, 'updated');
  return v_row;
end;
$$;

create or replace function public.delete_expense(p_expense_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.require_uid();
  if not private.can_modify_expense(p_expense_id) then
    raise exception 'Expense not found or you cannot delete it' using errcode = '42501';
  end if;
  perform private.notify_expense_participants(p_expense_id, 'deleted');
  delete from public.expenses where id = p_expense_id;
end;
$$;
