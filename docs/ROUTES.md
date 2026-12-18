# TripMate routes

The routes are defined in `lib/app/router.dart`. Their names and helper functions are in `lib/app/routes.dart`.

**Guard:** a signed-out user who opens any non-public path is sent to `/sign-in`. A signed-in user who opens `/onboarding`, `/sign-in` or `/sign-up` is sent to `/home`. An unknown path shows the "Not found" screen.

## Public (no sign-in needed)

| Path | Screen |
| --- | --- |
| `/splash` | Splash. The start location: it decides between onboarding, sign-in and home. |
| `/onboarding` | Three-slide introduction |
| `/sign-in` | Sign in |
| `/sign-up` | Create account |
| `/forgot-password` | Request a reset link |
| `/reset-password` | Choose a new password. Also opened from Settings → Change password. |
| `/verify-email` | Enter the 6-digit code |

## Bottom navigation (stateful shell)

| Path | Tab |
| --- | --- |
| `/home` | Home dashboard |
| `/explore` | Explore public trips |
| `/trips` | My trips: ongoing, upcoming, past, cancelled and archived |
| `/expenses` | Expenses overview |
| `/profile` | Profile |

## Full-screen routes

| Path | Screen | Notes |
| --- | --- | --- |
| `/profile-setup` | Profile setup after sign-up | |
| `/explore/trip/:tripId` | Public trip preview | Request to join, accept or decline an invite |
| `/trips/new` | Create trip | |
| `/invitations` | Your trip invitations | |
| `/trip/:tripId?tab=` | Trip workspace | `tab` = overview, itinerary, members, expenses, settlements or settings |
| `/trip/:tripId/edit` | Edit trip | Owner and admin only |
| `/trip/:tripId/permissions` | Role permissions | |
| `/trip/:tripId/report` | Trip analytics | |
| `/trip/:tripId/itinerary/new?date=` | Add activity | |
| `/trip/:tripId/itinerary/:itemId` | Activity details | |
| `/trip/:tripId/itinerary/:itemId/edit` | Edit activity | |
| `/trip/:tripId/members/invite` | Invite member | |
| `/trip/:tripId/members/requests` | Review join requests | |
| `/trip/:tripId/members/:memberId` | Member details | Change role, remove |
| `/trip/:tripId/settlements/new?from=&to=&amount=` | Record payment | `amount` is in paisa |
| `/expenses/all?tripId=` | All expenses | Optional trip filter |
| `/expenses/analytics` | Spending analytics | |
| `/expenses/balances` | Balances across trips | |
| `/expenses/new?tripId=` | Add expense | |
| `/expense/:expenseId` | Expense details | |
| `/expense/:expenseId/edit` | Edit expense | |
| `/settlement/:settlementId` | Payment details | The receiver confirms or disputes here |
| `/notifications` | Notifications | |
| `/notifications/:id` | Notification details | |
| `/profile/edit` | Edit profile | |
| `/settings` | Settings | Theme, language, privacy, sign out |
| `/settings/notifications` | Notification preferences | |
| `/help` | Help and FAQ | |
| `/about` | About and licences | |
| `/legal/privacy` | Privacy policy (draft) | |
| `/legal/terms` | Terms of service (draft) | |
| `/admin` | Admin console | Shown only when `isSystemAdmin` |
