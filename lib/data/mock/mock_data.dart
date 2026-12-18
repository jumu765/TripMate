// Demonstration data for the UI phase.
//
// Everything here is fictional sample content held in memory. It is NOT
// loaded from or saved to a server. Dates are relative to "today" so trip
// statuses (upcoming / ongoing / completed) always look realistic.
//
// When Supabase is connected, the repositories in `lib/data/repositories`
// will load real rows instead of calling these functions.

import '../../core/logic/split_calculator.dart';
import '../../core/utils/formatters.dart';
import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../models/booking.dart';
import '../models/expense.dart';
import '../models/itinerary_item.dart';
import '../models/settlement.dart';
import '../models/trip.dart';
import '../models/trip_member.dart';

/// The signed-in demo user.
const String mockCurrentUserId = 'u1';

DateTime _day(int offset, [int hour = 0, int minute = 0]) {
  final t = Dates.today().add(Duration(days: offset));
  return DateTime(t.year, t.month, t.day, hour, minute);
}

DateTime _ago({int days = 0, int hours = 0, int minutes = 0}) => DateTime.now()
    .subtract(Duration(days: days, hours: hours, minutes: minutes));

int _bdt(num taka) => (taka * 100).round();

List<AppUser> mockUsers() => [
  AppUser(
    id: 'u1',
    name: 'Ayaan Rahman',
    email: 'ayaan.rahman@example.com',
    phone: '+880 1711-000111',
    country: 'Bangladesh',
    bio: 'Weekend explorer. Always the one carrying the snacks.',
    colorIndex: 0,
    isSystemAdmin: true,
    joinedAt: _ago(days: 210),
  ),
  AppUser(
    id: 'u2',
    name: 'Nadia Islam',
    email: 'nadia.islam@example.com',
    phone: '+880 1811-000222',
    bio: 'Planner of plans. Spreadsheet enthusiast.',
    colorIndex: 1,
    joinedAt: _ago(days: 180),
  ),
  AppUser(
    id: 'u3',
    name: 'Tanvir Hasan',
    email: 'tanvir.hasan@example.com',
    phone: '+880 1911-000333',
    bio: 'Photographer and sunrise chaser.',
    colorIndex: 2,
    joinedAt: _ago(days: 160),
  ),
  AppUser(
    id: 'u4',
    name: 'Farhan Ahmed',
    email: 'farhan.ahmed@example.com',
    colorIndex: 3,
    joinedAt: _ago(days: 150),
  ),
  AppUser(
    id: 'u5',
    name: 'Sadia Karim',
    email: 'sadia.karim@example.com',
    bio: 'Food first, then sightseeing.',
    colorIndex: 4,
    joinedAt: _ago(days: 140),
  ),
  AppUser(
    id: 'u6',
    name: 'Rafi Chowdhury',
    email: 'rafi.chowdhury@example.com',
    colorIndex: 5,
    joinedAt: _ago(days: 120),
  ),
  AppUser(
    id: 'u7',
    name: 'Mehjabin Akter',
    email: 'mehjabin.akter@example.com',
    colorIndex: 6,
    joinedAt: _ago(days: 90),
  ),
  AppUser(
    id: 'u8',
    name: 'Imran Hossain',
    email: 'imran.hossain@example.com',
    colorIndex: 7,
    joinedAt: _ago(days: 75),
  ),
  AppUser(
    id: 'u9',
    name: 'Lamia Sultana',
    email: 'lamia.sultana@example.com',
    country: 'Bangladesh',
    colorIndex: 8,
    joinedAt: _ago(days: 60),
  ),
  AppUser(
    id: 'u10',
    name: 'Zarif Mahmud',
    email: 'zarif.mahmud@example.com',
    country: 'Nepal',
    colorIndex: 9,
    joinedAt: _ago(days: 40),
  ),
];

List<Trip> mockTrips() => [
  Trip(
    id: 't1',
    title: "Cox's Bazar Beach Escape",
    destination: "Cox's Bazar, Chattogram",
    description:
        'Five days by the longest natural sea beach in the world. Sunset at '
        'Laboni Point, a day trip along Marine Drive to Inani and Himchari, '
        'fresh seafood every night and plenty of time to do nothing at all.',
    ownerId: 'u1',
    startDate: _day(-2),
    endDate: _day(2),
    budgetCents: _bdt(60000),
    visibility: TripVisibility.private,
    category: TripCategory.beach,
    coverStyle: 0,
    createdAt: _ago(days: 35),
  ),
  Trip(
    id: 't2',
    title: 'Sajek Valley Cloud Trek',
    destination: 'Sajek, Rangamati',
    description:
        'Wake up above the clouds. We take the overnight bus to Khagrachari, '
        'jeep up to Sajek, hike Konglak Hill at sunrise and stay two nights '
        'in a wooden cottage at Ruilui Para.',
    ownerId: 'u2',
    startDate: _day(18),
    endDate: _day(21),
    budgetCents: _bdt(45000),
    visibility: TripVisibility.public,
    category: TripCategory.mountain,
    coverStyle: 6,
    createdAt: _ago(days: 12),
  ),
  Trip(
    id: 't3',
    title: 'Sundarbans Mangrove Safari',
    destination: 'Mongla, Khulna',
    description:
        'A three-night boat safari through the Sundarbans with a licensed '
        'guide: Karamjal, Kotka beach, Kochikhali and narrow creeks at dawn '
        'for the best chance of spotting deer, crocodiles and kingfishers.',
    ownerId: 'u1',
    startDate: _day(40),
    endDate: _day(43),
    budgetCents: _bdt(80000),
    visibility: TripVisibility.custom,
    category: TripCategory.forest,
    coverStyle: 2,
    createdAt: _ago(days: 4),
  ),
  Trip(
    id: 't4',
    title: 'Srimangal Tea Garden Retreat',
    destination: 'Srimangal, Moulvibazar',
    description:
        'Slow weekend among the tea estates: Lawachara forest walk, the '
        'famous seven-layer tea, and a cycling loop around Madhabpur Lake.',
    ownerId: 'u3',
    startDate: _day(-62),
    endDate: _day(-60),
    budgetCents: _bdt(30000),
    visibility: TripVisibility.private,
    category: TripCategory.forest,
    coverStyle: 2,
    createdAt: _ago(days: 90),
  ),
  Trip(
    id: 't5',
    title: 'Bandarban Nilgiri Hike',
    destination: 'Bandarban, Chattogram',
    description:
        'Planned hike to Nilgiri and Nafakhum. Cancelled because of heavy '
        'rain warnings in the hill tracts.',
    ownerId: 'u4',
    startDate: _day(-20),
    endDate: _day(-17),
    budgetCents: _bdt(40000),
    visibility: TripVisibility.private,
    category: TripCategory.mountain,
    coverStyle: 1,
    isCancelled: true,
    createdAt: _ago(days: 50),
  ),
  // ---- Discoverable trips the demo user has not joined ----
  Trip(
    id: 't6',
    title: "Saint Martin's Island Snorkel",
    destination: "Saint Martin's Island, Teknaf",
    description:
        'Ferry from Teknaf to the only coral island of Bangladesh. Snorkel at '
        'Chera Dwip, camp under the stars and eat coconut everything.',
    ownerId: 'u6',
    startDate: _day(30),
    endDate: _day(33),
    budgetCents: _bdt(55000),
    visibility: TripVisibility.public,
    category: TripCategory.beach,
    coverStyle: 3,
    createdAt: _ago(days: 8),
    maxMembers: 8,
  ),
  Trip(
    id: 't7',
    title: 'Kathmandu & Pokhara Circuit',
    destination: 'Kathmandu, Nepal',
    description:
        'Durbar squares, Swayambhunath at golden hour, then a scenic bus to '
        'Pokhara for paragliding, Phewa Lake and a sunrise at Sarangkot.',
    ownerId: 'u9',
    startDate: _day(55),
    endDate: _day(62),
    budgetCents: _bdt(240000),
    visibility: TripVisibility.public,
    category: TripCategory.cultural,
    coverStyle: 5,
    createdAt: _ago(days: 6),
    maxMembers: 10,
  ),
  Trip(
    id: 't8',
    title: 'Ratargul Swamp Boat Day',
    destination: 'Gowainghat, Sylhet',
    description:
        'A one-day trip to the freshwater swamp forest. Wooden boats through '
        'flooded trees, then lunch and tea in Sylhet town.',
    ownerId: 'u7',
    startDate: _day(9),
    endDate: _day(9),
    budgetCents: _bdt(8000),
    visibility: TripVisibility.public,
    category: TripCategory.adventure,
    coverStyle: 4,
    createdAt: _ago(days: 3),
    maxMembers: 6,
  ),
  Trip(
    id: 't9',
    title: 'Darjeeling Toy Train Weekend',
    destination: 'Darjeeling, India',
    description:
        'Ride the Himalayan toy train, visit Tiger Hill for Kanchenjunga at '
        'sunrise and tour a working tea estate.',
    ownerId: 'u10',
    startDate: _day(70),
    endDate: _day(73),
    budgetCents: _bdt(120000),
    visibility: TripVisibility.public,
    category: TripCategory.mountain,
    coverStyle: 1,
    createdAt: _ago(days: 2),
  ),
  Trip(
    id: 't10',
    title: 'Old Dhaka Heritage Walk',
    destination: 'Puran Dhaka, Dhaka',
    description:
        'Half-day walk through Lalbagh Fort, Ahsan Manzil and Shankhari '
        'Bazar, finishing with biryani and borhani.',
    ownerId: 'u8',
    startDate: _day(5),
    endDate: _day(5),
    budgetCents: _bdt(3000),
    visibility: TripVisibility.public,
    category: TripCategory.city,
    coverStyle: 4,
    createdAt: _ago(days: 1),
  ),
  // A Custom tour another user shared with the demo user.
  Trip(
    id: 't11',
    title: 'Tanguar Haor Houseboat',
    destination: 'Tahirpur, Sunamganj',
    description:
        'Two nights on a houseboat across the haor: sunrise on the water, '
        'the watchtower and the hills of Meghalaya on the horizon. Shared '
        'with a few friends only.',
    ownerId: 'u5',
    startDate: _day(20),
    endDate: _day(22),
    budgetCents: _bdt(45000),
    visibility: TripVisibility.custom,
    category: TripCategory.adventure,
    coverStyle: 5,
    createdAt: _ago(days: 2),
  ),
];

/// People selected to see Custom tours (demo).
List<AudienceEntry> mockAudience() => [
  AudienceEntry(
    id: 'a1',
    tripId: 't3',
    email: 'farhan.ahmed@example.com',
    userId: 'u4',
    createdAt: _ago(days: 3),
  ),
  AudienceEntry(
    id: 'a2',
    tripId: 't11',
    email: 'ayaan.rahman@example.com',
    userId: 'u1',
    createdAt: _ago(days: 1),
  ),
];

/// Booking requests (demo). Contact details are fictional.
List<TourBooking> mockBookings() => [
  // Requests on the demo user's own Custom tour, to manage.
  TourBooking(
    id: 'b1',
    tripId: 't3',
    userId: 'u4',
    fullName: 'Farhan Ahmed',
    phone: '+8801700000004',
    email: 'farhan.ahmed@example.com',
    participants: 2,
    preferredDate: _day(40),
    message: 'Two of us. Is there space for a camera tripod on the boat?',
    status: BookingStatus.pending,
    createdAt: _ago(hours: 5),
  ),
  // The demo user's own booking history.
  TourBooking(
    id: 'b2',
    tripId: 't10',
    userId: 'u1',
    fullName: 'Ayaan Rahman',
    phone: '+8801700000001',
    email: 'ayaan.rahman@example.com',
    participants: 1,
    preferredDate: _day(5),
    status: BookingStatus.confirmed,
    responseNote: 'See you at Lalbagh Fort gate at 8 am.',
    createdAt: _ago(days: 1),
    reviewedAt: _ago(hours: 20),
  ),
  TourBooking(
    id: 'b3',
    tripId: 't7',
    userId: 'u1',
    fullName: 'Ayaan Rahman',
    phone: '+8801700000001',
    email: 'ayaan.rahman@example.com',
    participants: 2,
    preferredDate: _day(55),
    status: BookingStatus.cancelled,
    createdAt: _ago(days: 3),
  ),
];

List<TripMember> mockMembers() {
  var n = 0;
  TripMember m(
    String trip,
    String user,
    TripRole role, {
    MembershipStatus status = MembershipStatus.active,
    int joinedDaysAgo = 30,
    String? invitedBy,
    String message = '',
  }) {
    n++;
    return TripMember(
      id: 'm$n',
      tripId: trip,
      userId: user,
      role: role,
      status: status,
      createdAt: _ago(days: joinedDaysAgo),
      joinedAt: status == MembershipStatus.active
          ? _ago(days: joinedDaysAgo)
          : null,
      invitedBy: invitedBy,
      message: message,
    );
  }

  return [
    // t1 Cox's Bazar (owner: demo user)
    m('t1', 'u1', TripRole.owner, joinedDaysAgo: 35),
    m('t1', 'u2', TripRole.admin, joinedDaysAgo: 34),
    m('t1', 'u3', TripRole.member, joinedDaysAgo: 33),
    m('t1', 'u4', TripRole.member, joinedDaysAgo: 30),
    m('t1', 'u5', TripRole.member, joinedDaysAgo: 28),
    m(
      't1',
      'u6',
      TripRole.member,
      status: MembershipStatus.invited,
      joinedDaysAgo: 3,
      invitedBy: 'u1',
      message: 'Join us for the last two days if you can!',
    ),
    m(
      't1',
      'u7',
      TripRole.member,
      status: MembershipStatus.requested,
      joinedDaysAgo: 1,
      message: "Nadia told me about this trip. I'd love to join for Inani day.",
    ),
    // t2 Sajek (owner: Nadia, demo user is admin)
    m('t2', 'u2', TripRole.owner, joinedDaysAgo: 12),
    m('t2', 'u1', TripRole.admin, joinedDaysAgo: 11),
    m('t2', 'u3', TripRole.member, joinedDaysAgo: 10),
    m('t2', 'u6', TripRole.member, joinedDaysAgo: 8),
    m(
      't2',
      'u8',
      TripRole.member,
      status: MembershipStatus.requested,
      joinedDaysAgo: 0,
      message: 'I have hiked Konglak before and can help with the route.',
    ),
    // t3 Sundarbans (owner: demo user)
    m('t3', 'u1', TripRole.owner, joinedDaysAgo: 4),
    m('t3', 'u5', TripRole.member, joinedDaysAgo: 3),
    m(
      't3',
      'u9',
      TripRole.member,
      status: MembershipStatus.invited,
      joinedDaysAgo: 2,
      invitedBy: 'u1',
    ),
    // t4 Srimangal (completed)
    m('t4', 'u3', TripRole.owner, joinedDaysAgo: 90),
    m('t4', 'u1', TripRole.member, joinedDaysAgo: 88),
    m('t4', 'u2', TripRole.member, joinedDaysAgo: 87),
    m('t4', 'u4', TripRole.member, joinedDaysAgo: 85),
    // t5 Bandarban (cancelled)
    m('t5', 'u4', TripRole.owner, joinedDaysAgo: 50),
    m('t5', 'u1', TripRole.member, joinedDaysAgo: 48),
    m('t5', 'u3', TripRole.member, joinedDaysAgo: 47),
    // Discoverable trips
    m('t6', 'u6', TripRole.owner, joinedDaysAgo: 8),
    m('t6', 'u7', TripRole.admin, joinedDaysAgo: 7),
    m('t6', 'u8', TripRole.member, joinedDaysAgo: 5),
    m('t7', 'u9', TripRole.owner, joinedDaysAgo: 6),
    m('t7', 'u10', TripRole.member, joinedDaysAgo: 5),
    m('t7', 'u2', TripRole.member, joinedDaysAgo: 4),
    m('t8', 'u7', TripRole.owner, joinedDaysAgo: 3),
    m('t8', 'u8', TripRole.member, joinedDaysAgo: 2),
    m(
      't8',
      'u1',
      TripRole.member,
      status: MembershipStatus.requested,
      joinedDaysAgo: 1,
      message: 'Count me in for the boat ride!',
    ),
    m('t9', 'u10', TripRole.owner, joinedDaysAgo: 2),
    m('t10', 'u8', TripRole.owner, joinedDaysAgo: 1),
    m('t10', 'u5', TripRole.member, joinedDaysAgo: 1),
    m('t11', 'u5', TripRole.owner, joinedDaysAgo: 2),
    // Invitation for the demo user
    m(
      't6',
      'u1',
      TripRole.member,
      status: MembershipStatus.invited,
      joinedDaysAgo: 0,
      invitedBy: 'u6',
      message: 'We need one more snorkeller. Interested?',
    ),
  ];
}

List<ItineraryItem> mockItinerary() {
  var n = 0;
  ItineraryItem i(
    String trip,
    String title,
    String location,
    DateTime start,
    ActivityType type, {
    DateTime? end,
    String notes = '',
    num cost = 0,
    String by = 'u1',
  }) {
    n++;
    return ItineraryItem(
      id: 'i$n',
      tripId: trip,
      title: title,
      location: location,
      startsAt: start,
      endsAt: end,
      type: type,
      notes: notes,
      estimatedCostCents: _bdt(cost),
      createdBy: by,
    );
  }

  return [
    // t1 Cox's Bazar — day 1 is two days ago
    i(
      't1',
      "Bus from Dhaka to Cox's Bazar",
      'Arambagh bus counter, Dhaka',
      _day(-2, 6, 30),
      ActivityType.transport,
      end: _day(-2, 15, 0),
      notes: 'Green Line AC sleeper. Meet at the counter 30 minutes early.',
      cost: 6000,
    ),
    i(
      't1',
      'Check in at Sea Pearl Resort',
      'Inani Beach Road',
      _day(-2, 15, 30),
      ActivityType.stay,
      notes: 'Two sea-view rooms booked under Nadia.',
      cost: 24000,
      by: 'u2',
    ),
    i(
      't1',
      'Sunset at Laboni Point',
      'Laboni Beach',
      _day(-2, 17, 15),
      ActivityType.sightseeing,
      end: _day(-2, 18, 30),
    ),
    i(
      't1',
      'Marine Drive to Himchari',
      'Himchari National Park',
      _day(-1, 9, 0),
      ActivityType.sightseeing,
      end: _day(-1, 13, 0),
      notes: 'Hire two CNGs for the day. Waterfall walk is short but steep.',
      cost: 1500,
      by: 'u3',
    ),
    i(
      't1',
      'Seafood dinner at Poushee',
      'Kolatoli Road',
      _day(-1, 20, 0),
      ActivityType.food,
      cost: 7500,
    ),
    i(
      't1',
      'Parasailing',
      'Sugandha Point',
      _day(0, 10, 0),
      ActivityType.activity,
      end: _day(0, 11, 30),
      notes: 'Only three of us are doing it. Weight limit applies.',
      cost: 6000,
    ),
    i(
      't1',
      'Inani rocky beach & lunch',
      'Inani Beach',
      _day(0, 13, 0),
      ActivityType.sightseeing,
      end: _day(0, 17, 0),
      cost: 2400,
      by: 'u4',
    ),
    i(
      't1',
      'Burmese Market shopping',
      'Bazar Ghata',
      _day(1, 11, 0),
      ActivityType.activity,
      notes: 'Pickles, sandals and gifts for family.',
    ),
    i(
      't1',
      'Beach bonfire night',
      'Hotel private beach',
      _day(1, 20, 0),
      ActivityType.activity,
      cost: 2000,
      by: 'u5',
    ),
    i(
      't1',
      "Return bus to Dhaka",
      "Kolatoli bus counter",
      _day(2, 21, 0),
      ActivityType.transport,
      cost: 6000,
    ),
    // t2 Sajek
    i(
      't2',
      'Night bus to Khagrachari',
      'Fakirapool, Dhaka',
      _day(17, 22, 30),
      ActivityType.transport,
      cost: 4800,
      by: 'u2',
    ),
    i(
      't2',
      'Jeep convoy to Sajek',
      'Khagrachari Shapla Chattar',
      _day(18, 9, 30),
      ActivityType.transport,
      notes: 'Army escort leaves at 10:30 sharp.',
      cost: 9000,
      by: 'u2',
    ),
    i(
      't2',
      'Check in at Cloud Nine Cottage',
      'Ruilui Para, Sajek',
      _day(18, 14, 0),
      ActivityType.stay,
      cost: 12000,
      by: 'u2',
    ),
    i(
      't2',
      'Konglak Hill sunrise hike',
      'Konglak Para',
      _day(19, 5, 0),
      ActivityType.activity,
      end: _day(19, 8, 0),
      notes: 'Bring headlamps and a light jacket.',
    ),
    i(
      't2',
      'Bamboo chicken dinner',
      'Sajek main road',
      _day(19, 19, 30),
      ActivityType.food,
      cost: 3200,
    ),
    // t3 Sundarbans
    i(
      't3',
      'Board the safari boat',
      'Mongla Port',
      _day(40, 8, 0),
      ActivityType.transport,
      notes: 'Bring photo ID for the forest permit.',
      cost: 60000,
    ),
    i(
      't3',
      'Karamjal wildlife centre',
      'Karamjal',
      _day(40, 11, 0),
      ActivityType.sightseeing,
    ),
    i(
      't3',
      'Dawn creek boat ride',
      'Kochikhali',
      _day(41, 5, 30),
      ActivityType.activity,
      notes: 'Best time to spot spotted deer and kingfishers.',
    ),
    // t4 Srimangal (completed)
    i(
      't4',
      'Train to Srimangal',
      'Kamalapur Railway Station',
      _day(-62, 6, 40),
      ActivityType.transport,
      cost: 2400,
      by: 'u3',
    ),
    i(
      't4',
      'Lawachara forest walk',
      'Lawachara National Park',
      _day(-62, 14, 0),
      ActivityType.sightseeing,
      by: 'u3',
    ),
    i(
      't4',
      'Seven-layer tea',
      'Nilkantha Tea Cabin',
      _day(-61, 17, 0),
      ActivityType.food,
      cost: 600,
      by: 'u3',
    ),
  ];
}

List<Expense> mockExpenses() {
  var n = 0;
  Expense e(
    String trip,
    String title,
    num taka,
    ExpenseCategory category,
    String paidBy,
    DateTime date,
    List<String> participants, {
    Map<String, int>? custom,
    String notes = '',
    bool receipt = false,
  }) {
    n++;
    final cents = _bdt(taka);
    return Expense(
      id: 'e$n',
      tripId: trip,
      title: title,
      amountCents: cents,
      category: category,
      paidBy: paidBy,
      date: date,
      splitMethod: custom == null ? SplitMethod.equal : SplitMethod.custom,
      shares: custom ?? SplitCalculator.equal(cents, participants),
      createdBy: paidBy,
      notes: notes,
      hasMockReceipt: receipt,
    );
  }

  const coxGroup = ['u1', 'u2', 'u3', 'u4', 'u5'];
  return [
    e(
      't1',
      'Bus tickets Dhaka → Cox\'s Bazar',
      6000,
      ExpenseCategory.transport,
      'u1',
      _day(-2, 6),
      coxGroup,
      receipt: true,
      notes: 'Five AC sleeper seats.',
    ),
    e(
      't1',
      'Sea Pearl Resort (2 rooms, 4 nights)',
      24000,
      ExpenseCategory.accommodation,
      'u2',
      _day(-2, 15),
      coxGroup,
      receipt: true,
    ),
    e(
      't1',
      'Himchari CNG rides',
      1500,
      ExpenseCategory.transport,
      'u3',
      _day(-1, 9),
      coxGroup,
    ),
    e(
      't1',
      'Seafood dinner at Poushee',
      7500,
      ExpenseCategory.food,
      'u3',
      _day(-1, 21),
      coxGroup,
      notes: 'Lobster was worth it.',
    ),
    e(
      't1',
      'Himchari entry tickets',
      1001,
      ExpenseCategory.tickets,
      'u4',
      _day(-1, 10),
      ['u1', 'u2', 'u3', 'u4'],
      notes: 'Sadia skipped the park.',
    ),
    e(
      't1',
      'Parasailing',
      6000,
      ExpenseCategory.activities,
      'u1',
      _day(0, 10),
      ['u1', 'u2', 'u5'],
      custom: {'u1': _bdt(2000), 'u2': _bdt(2000), 'u5': _bdt(2000)},
    ),
    e(
      't1',
      'Beach breakfast',
      1850,
      ExpenseCategory.food,
      'u5',
      _day(0, 8),
      coxGroup,
    ),
    e(
      't1',
      'Inani lunch & coconuts',
      2400,
      ExpenseCategory.food,
      'u4',
      _day(0, 13),
      ['u1', 'u3', 'u4'],
    ),
    // t2 Sajek (advance booking)
    e(
      't2',
      'Cottage advance booking',
      6000,
      ExpenseCategory.accommodation,
      'u2',
      _day(-3, 12),
      ['u1', 'u2', 'u3', 'u6'],
      receipt: true,
      notes: '50% advance. Balance due at check-in.',
    ),
    e(
      't2',
      'Bus tickets (round trip)',
      4800,
      ExpenseCategory.transport,
      'u1',
      _day(-1, 18),
      ['u1', 'u2', 'u3', 'u6'],
    ),
    // t4 Srimangal (completed)
    e(
      't4',
      'Train tickets',
      2400,
      ExpenseCategory.transport,
      'u3',
      _day(-62, 6),
      ['u1', 'u2', 'u3', 'u4'],
    ),
    e(
      't4',
      'Grand Sultan day pass',
      8000,
      ExpenseCategory.accommodation,
      'u1',
      _day(-62, 14),
      ['u1', 'u2', 'u3', 'u4'],
    ),
    e(
      't4',
      'Dinner at Panshi',
      3200,
      ExpenseCategory.food,
      'u2',
      _day(-61, 20),
      ['u1', 'u2', 'u3', 'u4'],
    ),
    e(
      't4',
      'Tea garden souvenirs',
      1200,
      ExpenseCategory.shopping,
      'u4',
      _day(-60, 11),
      ['u2', 'u4'],
    ),
  ];
}

List<Settlement> mockSettlements() => [
  Settlement(
    id: 's1',
    tripId: 't1',
    fromUserId: 'u4',
    toUserId: 'u2',
    amountCents: _bdt(1500),
    status: SettlementStatus.confirmed,
    recordedAt: _ago(hours: 20),
    recordedBy: 'u4',
    method: 'bKash',
    resolvedAt: _ago(hours: 18),
  ),
  Settlement(
    id: 's2',
    tripId: 't1',
    fromUserId: 'u5',
    toUserId: 'u1',
    amountCents: _bdt(1000),
    status: SettlementStatus.pending,
    recordedAt: _ago(hours: 3),
    recordedBy: 'u5',
    method: 'Nagad',
    note: 'Part payment for the bus tickets.',
  ),
  // Srimangal — fully settled
  Settlement(
    id: 's3',
    tripId: 't4',
    fromUserId: 'u4',
    toUserId: 'u1',
    amountCents: _bdt(2800),
    status: SettlementStatus.confirmed,
    recordedAt: _ago(days: 58),
    recordedBy: 'u4',
    method: 'Cash',
    resolvedAt: _ago(days: 58),
  ),
  Settlement(
    id: 's4',
    tripId: 't4',
    fromUserId: 'u3',
    toUserId: 'u1',
    amountCents: _bdt(1100),
    status: SettlementStatus.confirmed,
    recordedAt: _ago(days: 57),
    recordedBy: 'u3',
    method: 'bKash',
    resolvedAt: _ago(days: 57),
  ),
  Settlement(
    id: 's5',
    tripId: 't4',
    fromUserId: 'u2',
    toUserId: 'u1',
    amountCents: _bdt(100),
    status: SettlementStatus.rejected,
    recordedAt: _ago(days: 57),
    recordedBy: 'u2',
    method: 'Cash',
    note: 'Recorded twice by mistake.',
    resolvedAt: _ago(days: 56),
  ),
];

List<AppNotification> mockNotifications() => [
  AppNotification(
    id: 'n1',
    type: NotificationType.joinRequest,
    title: 'New join request',
    body:
        "Mehjabin Akter asked to join Cox's Bazar Beach Escape: "
        "\"I'd love to join for Inani day.\"",
    tripId: 't1',
    actorId: 'u7',
    createdAt: _ago(minutes: 25),
  ),
  AppNotification(
    id: 'n2',
    type: NotificationType.settlement,
    title: 'Settlement awaiting your confirmation',
    body: 'Sadia Karim recorded a ৳1,000 payment to you via Nagad.',
    tripId: 't1',
    actorId: 'u5',
    createdAt: _ago(hours: 3),
  ),
  AppNotification(
    id: 'n3',
    type: NotificationType.invitation,
    title: "You're invited to Saint Martin's Island Snorkel",
    body: 'Rafi Chowdhury invited you: "We need one more snorkeller."',
    tripId: 't6',
    actorId: 'u6',
    createdAt: _ago(hours: 5),
  ),
  AppNotification(
    id: 'n4',
    type: NotificationType.expense,
    title: 'New expense: Inani lunch & coconuts',
    body: 'Farhan Ahmed added ৳2,400 split between 3 people. Your share: ৳800.',
    tripId: 't1',
    actorId: 'u4',
    createdAt: _ago(hours: 7),
  ),
  AppNotification(
    id: 'n5',
    type: NotificationType.itinerary,
    title: 'Itinerary updated',
    body: 'Sadia Karim added "Beach bonfire night" for tomorrow at 8:00 PM.',
    tripId: 't1',
    actorId: 'u5',
    createdAt: _ago(hours: 22),
    isRead: true,
  ),
  AppNotification(
    id: 'n6',
    type: NotificationType.joinRequest,
    title: 'New join request',
    body: 'Imran Hossain asked to join Sajek Valley Cloud Trek.',
    tripId: 't2',
    actorId: 'u8',
    createdAt: _ago(days: 1, hours: 2),
  ),
  AppNotification(
    id: 'n7',
    type: NotificationType.settlement,
    title: 'Payment confirmed',
    body: 'Nadia Islam confirmed ৳1,500 from Farhan Ahmed.',
    tripId: 't1',
    actorId: 'u2',
    createdAt: _ago(days: 1, hours: 4),
    isRead: true,
  ),
  AppNotification(
    id: 'n8',
    type: NotificationType.expense,
    title: 'New expense: Bus tickets (round trip)',
    body: 'You added ৳4,800 to Sajek Valley Cloud Trek.',
    tripId: 't2',
    actorId: 'u1',
    createdAt: _ago(days: 1, hours: 6),
    isRead: true,
  ),
  AppNotification(
    id: 'n9',
    type: NotificationType.settlement,
    title: 'Settlement reminder',
    body:
        'Sajek trip starts in 18 days. Settle the cottage advance with Nadia.',
    tripId: 't2',
    createdAt: _ago(days: 2),
    isRead: true,
  ),
  AppNotification(
    id: 'n10',
    type: NotificationType.system,
    title: 'Welcome to TripMate',
    body:
        'This is a demo build. Trips, expenses and notifications you see are '
        'sample data stored only on this device.',
    createdAt: _ago(days: 6),
    isRead: true,
  ),
];
