-- =============================================================================
-- TripMate · 006 · Settlements and balances
--
-- Balances are derived, never stored:
--   net = paid − share + sent − received
-- where sent/received only count CONFIRMED settlements. A positive net means
-- the member should get money back.
-- =============================================================================

create table public.settlements (
  id            uuid primary key default gen_random_uuid(),
  trip_id       uuid not null references public.trips (id) on delete cascade,
  from_user_id  uuid not null,
  to_user_id    uuid not null,
  amount        numeric(12, 2) not null check (amount > 0),
  currency      char(3) not null default 'BDT' check (currency ~ '^[A-Z]{3}$'),
  method        public.settlement_method not null default 'cash',
  note          text not null default '' check (char_length(note) <= 280),
  status        public.settlement_status not null default 'pending',
  recorded_by   uuid default auth.uid() references public.profiles (id) on delete set null,
  resolved_by   uuid references public.profiles (id) on delete set null,
  resolved_at   timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  constraint settlements_different_people check (from_user_id <> to_user_id),
  constraint settlements_resolved check ((status = 'pending') = (resolved_at is null)),
  constraint settlements_from_fk foreign key (trip_id, from_user_id)
    references public.trip_members (trip_id, user_id),
  constraint settlements_to_fk foreign key (trip_id, to_user_id)
    references public.trip_members (trip_id, user_id)
);

create index settlements_trip_idx on public.settlements (trip_id, status, created_at desc);
create index settlements_from_idx on public.settlements (from_user_id);
create index settlements_to_idx on public.settlements (to_user_id, status);

create trigger settlements_set_updated_at
  before update on public.settlements
  for each row execute function private.set_updated_at();

-- Once resolved, a settlement is final (keeps balances auditable).
create or replace function private.guard_settlement_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.status <> 'pending' then
    raise exception 'This payment has already been %', old.status using errcode = 'P0001';
  end if;
  if (new.trip_id, new.from_user_id, new.to_user_id, new.amount, new.recorded_by, new.created_at)
     is distinct from
     (old.trip_id, old.from_user_id, old.to_user_id, old.amount, old.recorded_by, old.created_at) then
    raise exception 'Only the status of a recorded payment can change' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create trigger settlements_guard_update
  before update on public.settlements
  for each row execute function private.guard_settlement_update();

-- -----------------------------------------------------------------------------
-- Balances
-- -----------------------------------------------------------------------------

-- Per-member balance for every trip the caller can see. SECURITY INVOKER:
-- RLS on the underlying tables limits rows to the caller's own trips.
create view public.trip_member_balances
with (security_invoker = true)
as
select
  m.trip_id,
  m.user_id,
  m.role,
  m.status as member_status,
  coalesce(paid.total, 0)::numeric(12, 2)                 as paid,
  coalesce(share.total, 0)::numeric(12, 2)                as share,
  coalesce(sent.total, 0)::numeric(12, 2)                 as sent,
  coalesce(received.total, 0)::numeric(12, 2)             as received,
  (coalesce(paid.total, 0) - coalesce(share.total, 0)
   + coalesce(sent.total, 0) - coalesce(received.total, 0))::numeric(12, 2) as net
from public.trip_members m
left join lateral (
  select sum(e.amount) as total from public.expenses e
  where e.trip_id = m.trip_id and e.paid_by = m.user_id) paid on true
left join lateral (
  select sum(s.share_amount) as total from public.expense_splits s
  where s.trip_id = m.trip_id and s.user_id = m.user_id) share on true
left join lateral (
  select sum(st.amount) as total from public.settlements st
  where st.trip_id = m.trip_id and st.from_user_id = m.user_id
    and st.status = 'confirmed') sent on true
left join lateral (
  select sum(st.amount) as total from public.settlements st
  where st.trip_id = m.trip_id and st.to_user_id = m.user_id
    and st.status = 'confirmed') received on true;

comment on view public.trip_member_balances is
  'net = paid − share + sent − received (confirmed settlements only). Nets sum to zero per trip.';

-- Trusted balance for one member (used by leave/remove checks).
create or replace function private.member_net_balance(p_trip_id uuid, p_user_id uuid)
returns numeric
language sql
stable
security definer
set search_path = ''
as $$
  select
      coalesce((select sum(amount) from public.expenses
                where trip_id = p_trip_id and paid_by = p_user_id), 0)
    - coalesce((select sum(share_amount) from public.expense_splits
                where trip_id = p_trip_id and user_id = p_user_id), 0)
    + coalesce((select sum(amount) from public.settlements
                where trip_id = p_trip_id and from_user_id = p_user_id
                  and status = 'confirmed'), 0)
    - coalesce((select sum(amount) from public.settlements
                where trip_id = p_trip_id and to_user_id = p_user_id
                  and status = 'confirmed'), 0);
$$;

-- Fewest-payments suggestions: the largest debtor pays the largest creditor,
-- repeated. At most n−1 payments. Same algorithm as the app.
create or replace function public.suggest_settlements(p_trip_id uuid)
returns table (from_user_id uuid, to_user_id uuid, amount numeric)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_cred_ids uuid[];
  v_cred_amt numeric[];
  v_debt_ids uuid[];
  v_debt_amt numeric[];
  ci integer := 1;
  di integer := 1;
  v_pay numeric;
begin
  perform private.require_uid();
  if not private.is_or_was_trip_member(p_trip_id) then
    raise exception 'Trip not found' using errcode = 'P0002';
  end if;

  -- Ties are broken by join order (the order the app lists members in), so
  -- the suggestions are stable between calls.
  select array_agg(b.user_id order by b.net desc, b.joined_at, b.user_id),
         array_agg(b.net order by b.net desc, b.joined_at, b.user_id)
  into v_cred_ids, v_cred_amt
  from (select m.user_id, m.joined_at,
               private.member_net_balance(p_trip_id, m.user_id) as net
        from public.trip_members m where m.trip_id = p_trip_id) b
  where b.net > 0;

  select array_agg(b.user_id order by b.net desc, b.joined_at, b.user_id),
         array_agg(b.net order by b.net desc, b.joined_at, b.user_id)
  into v_debt_ids, v_debt_amt
  from (select m.user_id, m.joined_at,
               -private.member_net_balance(p_trip_id, m.user_id) as net
        from public.trip_members m where m.trip_id = p_trip_id) b
  where b.net > 0;

  while ci <= coalesce(array_length(v_cred_ids, 1), 0)
    and di <= coalesce(array_length(v_debt_ids, 1), 0) loop
    v_pay := least(v_cred_amt[ci], v_debt_amt[di]);
    if v_pay > 0 then
      from_user_id := v_debt_ids[di];
      to_user_id := v_cred_ids[ci];
      amount := v_pay;
      return next;
    end if;
    v_cred_amt[ci] := v_cred_amt[ci] - v_pay;
    v_debt_amt[di] := v_debt_amt[di] - v_pay;
    if v_cred_amt[ci] = 0 then ci := ci + 1; end if;
    if v_debt_amt[di] = 0 then di := di + 1; end if;
  end loop;
end;
$$;

-- -----------------------------------------------------------------------------
-- API
-- -----------------------------------------------------------------------------

-- Record that one member paid another. If the receiver records it, it is
-- confirmed immediately; otherwise the receiver must confirm it.
create or replace function public.record_settlement(
  p_trip_id  uuid,
  p_from     uuid,
  p_to       uuid,
  p_amount   numeric,
  p_method   public.settlement_method default 'cash',
  p_note     text default '')
returns public.settlements
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid  uuid := private.require_uid();
  v_trip public.trips;
  v_row  public.settlements;
begin
  select * into v_trip from public.trips where id = p_trip_id;
  if not private.is_trip_member(p_trip_id) then
    raise exception 'Only trip members can record payments' using errcode = '42501';
  end if;
  if v_trip.archived_at is not null then
    raise exception 'This trip is archived' using errcode = 'P0001';
  end if;
  if p_from = p_to then
    raise exception 'Payer and receiver must be different' using errcode = 'P0001';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount <> round(p_amount, 2) then
    raise exception 'Enter an amount greater than zero with at most 2 decimals'
      using errcode = 'P0001';
  end if;
  if (select count(*) from public.trip_members
      where trip_id = p_trip_id and user_id in (p_from, p_to) and status = 'active') <> 2 then
    raise exception 'Both people must be active members of this trip' using errcode = 'P0001';
  end if;

  insert into public.settlements
    (trip_id, from_user_id, to_user_id, amount, currency, method, note, recorded_by,
     status, resolved_by, resolved_at)
  values
    (p_trip_id, p_from, p_to, p_amount, v_trip.currency, p_method,
     btrim(coalesce(p_note, '')), v_uid,
     case when v_uid = p_to then 'confirmed' else 'pending' end::public.settlement_status,
     case when v_uid = p_to then v_uid end,
     case when v_uid = p_to then now() end)
  returning * into v_row;
  return v_row;
end;
$$;

-- The receiver confirms (or disputes) a pending payment.
create or replace function public.respond_to_settlement(
  p_settlement_id uuid, p_confirm boolean)
returns public.settlements
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_row public.settlements;
begin
  select * into v_row from public.settlements where id = p_settlement_id for update;
  if v_row.id is null or not private.is_or_was_trip_member(v_row.trip_id) then
    raise exception 'Payment not found' using errcode = 'P0002';
  end if;
  if v_row.to_user_id <> v_uid then
    raise exception 'Only the person who received the money can confirm it'
      using errcode = '42501';
  end if;
  if v_row.status <> 'pending' then
    raise exception 'This payment has already been %', v_row.status using errcode = 'P0001';
  end if;

  update public.settlements
  set status = case when p_confirm then 'confirmed' else 'rejected' end::public.settlement_status,
      resolved_by = v_uid,
      resolved_at = now()
  where id = p_settlement_id
  returning * into v_row;
  return v_row;
end;
$$;

-- The person who recorded a still-pending payment can withdraw it.
create or replace function public.cancel_settlement(p_settlement_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
begin
  delete from public.settlements
  where id = p_settlement_id and status = 'pending'
    and (recorded_by = v_uid or from_user_id = v_uid);
  if not found then
    raise exception 'Only a pending payment you recorded can be cancelled'
      using errcode = 'P0001';
  end if;
end;
$$;
