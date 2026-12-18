-- =============================================================================
-- TripMate · 014 · "Custom" tour visibility
--
-- Adds the value only. PostgreSQL does not allow a new enum value to be used
-- in the same transaction that adds it, so everything that uses 'custom'
-- (audience table, access rules) is in 015.
--
-- Additive: no existing trip row changes. The app shows the three options
-- Public, Private and Custom. Existing 'invite_only' trips keep their stored
-- value and the exact same access rules they had before (hidden; members and
-- invitees only); the app presents them as Private, which has identical rules.
-- =============================================================================

alter type public.trip_visibility add value if not exists 'custom';
