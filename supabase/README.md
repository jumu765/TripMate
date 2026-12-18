# Supabase

This directory holds the local configuration for your Supabase project, along with the migrations, functions, and seed data you add over time. Commit it to version control, but leave out local CLI state such as `.temp/` and any file with secrets, like `functions/.env`.

Run `supabase --help` to see what the CLI can do, or read the [local development guide](https://supabase.com/docs/guides/local-development).

[Supabase](https://supabase.com) is an open source Postgres development platform.

## Tour reminders (migrations 021 and 022)

In-app only (no email). A `pg_cron` job, `tripmate-tour-reminders`, runs
`private.generate_tour_reminders()` every 10 minutes. It adds a notification
3 days, 2 days and 1 day before a trip's `start_date`, counted in Bangladesh
calendar days (`Asia/Dhaka`), for every active member of trips that are not
cancelled or archived. The full rules are in the header of
`migrations/20261219000022_tour_reminders.sql`.

- No duplicates: `private.tour_reminder_deliveries` has a UNIQUE key on
  (trip, user, days before, start date).
- When a trip's start date changes, the reminders about the old date are removed
  and new ones follow the new date.
- Users can turn them off under Profile > Notifications > Trip reminders.

Check the job locally:

```sql
select jobname, schedule, active from cron.job;
select status, return_message, start_time from cron.job_run_details
order by start_time desc limit 5;
```

Tests: `npx supabase test db` (file `tests/database/13_tour_reminders.test.sql`).

Hosted project (only when you decide to deploy):

```bash
npx supabase db push --remote --dry-run   # should list 021 and 022 (and any earlier pending ones)
npx supabase db push --remote
```

`pg_cron` is available on every Supabase project; the migration enables it and
schedules the job. Afterwards, check that the job exists under Dashboard >
Integrations > Cron.
