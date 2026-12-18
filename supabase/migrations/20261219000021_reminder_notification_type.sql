-- =============================================================================
-- TripMate · 021 · A notification type for automatic tour reminders
--
-- Additive only. Kept in its own migration because PostgreSQL does not allow
-- a new enum value to be used in the same transaction that adds it; 022 uses
-- it.
-- =============================================================================

alter type public.notification_type add value if not exists 'reminder';
