-- =============================================================================
-- TripMate · 016 · Explore Bangladesh: Bangla (bn) columns
--
-- The existing text columns hold English. Each translatable column gets a
-- nullable *_bn twin (for example name / name_bn, introduction /
-- introduction_bn). NULL means no Bangla text yet; the app then says so
-- instead of showing the wrong language.
--
-- Additive only: ADD COLUMN with no default, so no existing row is rewritten
-- or changed. Existing RLS policies and table grants cover the new columns
-- (reads: published content for signed-in users; writes: system admins).
-- =============================================================================

alter table public.explore_categories
  add column if not exists name_bn text check (name_bn is null or char_length(name_bn) between 1 and 120),
  add column if not exists description_bn text check (description_bn is null or char_length(description_bn) between 1 and 450);

alter table public.explore_destinations
  add column if not exists name_bn text check (name_bn is null or char_length(name_bn) between 1 and 160),
  add column if not exists district_bn text check (district_bn is null or char_length(district_bn) between 1 and 80),
  add column if not exists upazila_bn text check (upazila_bn is null or char_length(upazila_bn) between 1 and 80),
  add column if not exists division_bn text check (division_bn is null or char_length(division_bn) between 1 and 40),
  add column if not exists summary_bn text check (summary_bn is null or char_length(summary_bn) between 1 and 600),
  add column if not exists why_famous_bn text check (why_famous_bn is null or char_length(why_famous_bn) between 1 and 1500),
  add column if not exists introduction_bn text check (introduction_bn is null or char_length(introduction_bn) between 1 and 6000),
  add column if not exists history_bn text check (history_bn is null or char_length(history_bn) between 1 and 6000);

alter table public.explore_attractions
  add column if not exists name_bn text check (name_bn is null or char_length(name_bn) between 1 and 160),
  add column if not exists description_bn text check (description_bn is null or char_length(description_bn) between 1 and 3000);

alter table public.explore_activities
  add column if not exists name_bn text check (name_bn is null or char_length(name_bn) between 1 and 240),
  add column if not exists description_bn text check (description_bn is null or char_length(description_bn) between 1 and 1500);

alter table public.explore_travel_guides
  add column if not exists title_bn text check (title_bn is null or char_length(title_bn) between 1 and 240),
  add column if not exists body_bn text check (body_bn is null or char_length(body_bn) between 1 and 4500);

alter table public.explore_transport_guides
  add column if not exists title_bn text check (title_bn is null or char_length(title_bn) between 1 and 240),
  add column if not exists body_bn text check (body_bn is null or char_length(body_bn) between 1 and 4500);

alter table public.explore_accommodation_guides
  add column if not exists title_bn text check (title_bn is null or char_length(title_bn) between 1 and 240),
  add column if not exists body_bn text check (body_bn is null or char_length(body_bn) between 1 and 4500);

alter table public.explore_food_guides
  add column if not exists title_bn text check (title_bn is null or char_length(title_bn) between 1 and 240),
  add column if not exists body_bn text check (body_bn is null or char_length(body_bn) between 1 and 4500);

alter table public.explore_safety_tips
  add column if not exists title_bn text check (title_bn is null or char_length(title_bn) between 1 and 240),
  add column if not exists body_bn text check (body_bn is null or char_length(body_bn) between 1 and 4500);
