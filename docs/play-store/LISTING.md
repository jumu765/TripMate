# TripMate: Google Play listing draft

Draft text and answers for Play Console. Review every answer against the final build before submitting.

## App details

- **App name:** TripMate
- **Short description (max 80 characters):** Plan group trips, share the itinerary and split expenses without the maths.
- **Category:** Travel & Local
- **Tags:** trip planner, group travel, expense splitting
- **Contact email:** *(your support address)*
- **Price:** Free, no ads, no in-app purchases

## Full description (max 4,000 characters)

TripMate keeps a group trip in one place: who's coming, what's planned, and who owes what.

**Plan together**
- Create a trip with dates, destination, budget and a cover photo.
- Invite friends by email, or open the trip so others can ask to join.
- Owners and admins approve members and decide who can add plans and expenses.

**Share the itinerary**
- Build a day-by-day plan with times, places, notes and estimated costs.
- Everyone in the trip sees the same up-to-date schedule.

**Split expenses fairly**
- Add an expense in seconds and attach a photo of the receipt.
- Split it equally, by exact amounts, by percentage, or between selected people.
- Amounts are always exact to the paisa: shares add up to the total, every time.

**Settle up simply**
- See who owes whom at a glance, with the fewest payments needed to settle.
- Record cash, bKash, Nagad or bank transfer payments; the receiver confirms them.

**Stay on budget**
- Track spending against the trip budget and by category.
- Reports show each member's contributions and balance.

Your trips are private to their members. Public trips show only a summary until you join.

## Permissions explanation

| Permission | Why |
|---|---|
| Internet | To sign in and sync trips, itineraries, expenses, settlements and photos with TripMate's server. |

TripMate doesn't ask for location, contacts, camera or storage permissions. Photos for avatars, trip covers and receipts come from Android's system photo picker or the phone's camera app, which share only the photo the user picks or takes.

## Privacy policy requirements

Google Play requires a public privacy policy URL (an HTML page, not a PDF). The in-app policy (`lib/features/profile/legal_screen.dart`) can be published as that page once it covers:

- **Who runs the app** and a contact address.
- **What is collected:** name, email, optional phone, country and bio; profile photo; trips, itinerary, expenses, receipt photos, settlements; notification preferences.
- **Why:** to provide the service only. No advertising, no selling data, no tracking SDKs.
- **Where it is stored:** Supabase (name the hosting region), encrypted in transit (HTTPS) and at rest.
- **Who can see it:** members of the same trip see trip data and member names and photos; nothing is public unless a trip is made public (summary only).
- **Retention and deletion:** how to delete the account in the app and on the web, and what happens to shared trip records afterwards.
- **Children:** not directed at children under 13.
- **Changes** to the policy and its effective date.

## Data safety form (draft answers)

- **Does the app collect or share user data?** Collects: yes. Shares with third parties: no. Supabase acts as a service provider, which Play does not count as sharing.
- **Encrypted in transit:** yes (HTTPS only in release builds).
- **Users can request deletion:** yes. In the app: Settings → Delete account. Web link for the form: https://tripmate-8hr.pages.dev (sign in → Profile → Settings → Delete account). Shared trip records (expenses, settlements, messages) are kept anonymised as "Deleted user" for the other members; say so in the form.

| Data type | Collected | Purpose | Optional? |
|---|---|---|---|
| Name, email address | Yes | Account management, app functionality | Required |
| Phone number | Yes | App functionality (profile) | Optional |
| Photos (avatar, trip cover, receipts) | Yes | App functionality | Optional |
| Other user-generated content (trips, plans, expenses) | Yes | App functionality | Required to use the app |
| Financial info: purchase history / other | Yes (amounts people record) | App functionality | Required to use the app |
| Location, contacts, device IDs, analytics, crash logs | No | — | — |

## Store assets

- App icon 512×512: `docs/play-store/icon-512.png`
- Feature graphic 1024×500: still to make
- Phone screenshots (2–8): take them from a release build on a phone
