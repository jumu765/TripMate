import 'package:material_ui/material_ui.dart';

import 'models/destination.dart';
import 'models/trip.dart';

/// The destinations in the Home "Featured destinations" carousel, in order.
///
/// Static guide content written for TripMate, not live data. Photos are
/// bundled in `assets/destinations/` (downscaled to 1280 px) from Wikimedia
/// Commons under the licences credited below; keep the credits with them.
const featuredDestinations = <FeaturedDestination>[
  FeaturedDestination(
    id: 'coxs-bazar',
    name: "Cox's Bazar",
    location: "Cox's Bazar · Chattogram Division",
    tagline: 'Sun, surf and the longest natural sea beach on Earth.',
    description:
        "Cox's Bazar's beach runs for about 120 km along the Bay of Bengal, "
        'making it the longest unbroken natural sea beach in the world. Spend '
        'the day on wide golden sand, ride the Marine Drive past the hills to '
        'Inani and Himchari, and finish with seafood as the sun sets over '
        'the water.',
    highlights: [
      'Laboni & Sugandha Point',
      'Marine Drive',
      'Inani Beach',
      'Himchari waterfall',
      'Sunset seafood',
    ],
    bestTime: 'November to February: calm sea and cool, dry days.',
    gettingThere:
        "Fly from Dhaka to Cox's Bazar (about 1 hour), take the direct "
        'train, or an overnight bus.',
    travelTip:
        'Swim only where lifeguards are on duty and red flags are not up; '
        'currents can be strong.',
    imageAsset: 'assets/destinations/coxs_bazar.jpg',
    placeholderColor: Color(0xFF3B556B),
    credit: PhotoCredit(
      author: 'Md Faysal Ahmed',
      license: 'CC0',
      sourceUrl: "https://commons.wikimedia.org/wiki/File:Cox%27s_Bazar_beach_(3991311).jpg",
    ),
    category: TripCategory.beach,
    tripDestination: "Cox's Bazar, Chattogram",
    searchTerms: ['cox', 'inani', 'himchari'],
  ),
  FeaturedDestination(
    id: 'sylhet',
    name: 'Sylhet',
    location: 'Sylhet · Sylhet Division',
    tagline: 'Rolling tea gardens and a forest that grows in the water.',
    description:
        "Sylhet is Bangladesh's tea country: green hills combed with tea "
        'bushes, clear rivers and the Ratargul Swamp Forest, where you glide '
        'by boat between trees standing in water. Jaflong, Lalakhal and the '
        'shrines of Hazrat Shahjalal and Shahporan are close by.',
    highlights: [
      'Ratargul Swamp Forest',
      'Tea gardens',
      'Jaflong',
      'Lalakhal',
      'Shahjalal Dargah',
    ],
    bestTime:
        'July to October for a flooded Ratargul; tea gardens are green '
        'all year.',
    gettingThere:
        'Fly from Dhaka (about 45 minutes), or take an intercity train '
        'or bus (about 6–7 hours).',
    travelTip:
        'Hire a boat from the official ghat at Ratargul and agree the '
        'fare before you set off.',
    imageAsset: 'assets/destinations/sylhet.jpg',
    placeholderColor: Color(0xFF2E373F),
    credit: PhotoCredit(
      author: 'Abdulmominbd',
      license: 'CC BY-SA 4.0',
      sourceUrl: 'https://commons.wikimedia.org/wiki/File:Ratargul-02.jpg',
    ),
    category: TripCategory.forest,
    tripDestination: 'Sylhet',
    searchTerms: ['sylhet', 'ratargul', 'jaflong', 'lalakhal', 'srimangal'],
  ),
  FeaturedDestination(
    id: 'sadapathor',
    name: 'Sadapathor',
    location: 'Bholaganj, Companiganj · Sylhet Division',
    tagline: 'Clear water rushing over a riverbed of white stones.',
    description:
        'At Bholaganj, the Dhalai River tumbles out of the Meghalaya hills '
        'onto a wide bed of white and grey stones, the "sada pathor" that '
        'gives the place its name. Cool, clear water, green hills on the '
        'border and a short boat ride from the ghat make it a favourite day '
        'trip from Sylhet.',
    highlights: [
      'White stone riverbed',
      'Dhalai River',
      'Meghalaya hill views',
      'Boat ride from Bholaganj ghat',
    ],
    bestTime:
        'June to October, when the river flows clear over the stones. '
        'Avoid days of heavy rain.',
    gettingThere:
        'About 35 km from Sylhet city by road to Bholaganj, then a short '
        'boat ride from the ghat.',
    travelTip:
        'The current is stronger than it looks: stay in shallow water and '
        'wear a life jacket on the boat.',
    imageAsset: 'assets/destinations/sadapathor.jpg',
    placeholderColor: Color(0xFF444443),
    credit: PhotoCredit(
      author: 'Rahirafsan',
      license: 'CC BY-SA 4.0',
      sourceUrl:
          'https://commons.wikimedia.org/wiki/File:Bholaganj_Sada_Pathor.jpg',
    ),
    category: TripCategory.forest,
    tripDestination: 'Sadapathor, Bholaganj, Sylhet',
    searchTerms: ['sada', 'shada', 'bholaganj'],
  ),
  FeaturedDestination(
    id: 'bandarban',
    name: 'Bandarban',
    location: 'Bandarban Hill District · Chattogram Division',
    tagline: 'Layer after layer of green hills above the clouds.',
    description:
        "Bandarban is home to some of Bangladesh's highest hills and to the "
        'Marma, Bawm and other hill communities. Watch clouds drift below '
        'you at Nilgiri and Nilachal, visit the golden Buddha Dhatu Jadi '
        'temple, and trek to Boga Lake or the Nafakhum waterfall.',
    highlights: [
      'Nilgiri',
      'Nilachal',
      'Golden Temple',
      'Boga Lake',
      'Nafakhum',
    ],
    bestTime: 'October to March: clear views and comfortable trekking.',
    gettingThere:
        'Bus from Dhaka (about 8–10 hours) or from Chattogram (about '
        '2–3 hours), then local jeeps.',
    travelTip:
        'Some remote areas need a permit or can be closed at short notice. '
        'Check with local authorities before you go.',
    imageAsset: 'assets/destinations/bandarban.jpg',
    placeholderColor: Color(0xFF4D4F4E),
    credit: PhotoCredit(
      author: 'Tanvir Rahat',
      license: 'CC BY-SA 4.0',
      sourceUrl: 'https://commons.wikimedia.org/wiki/File:Nilgiri,_Bandarban,_Bangladesh.jpg',
    ),
    category: TripCategory.mountain,
    tripDestination: 'Bandarban, Chattogram',
    searchTerms: ['bandarban', 'nilgiri', 'nilachal', 'nafakhum', 'boga'],
  ),
  FeaturedDestination(
    id: 'tetulia',
    name: 'Kanchanjungha View',
    location: 'Tetulia, Panchagarh · Rangpur Division',
    tagline: 'See the Himalayas glow at sunrise from Bangladesh.',
    description:
        "From Tetulia, at Bangladesh's northern tip, the snow-capped "
        'Kanchenjunga massif rises above the horizon on clear mornings, '
        'turning pink and gold at sunrise. Watch it from the Dak Bungalow '
        'on the Mahananda River, then wander through the tea gardens of '
        'Panchagarh.',
    highlights: [
      'Sunrise mountain view',
      'Tetulia Dak Bungalow',
      'Mahananda River',
      'Tea gardens',
      'Banglabandha',
    ],
    bestTime:
        'Mid-October to early December, early in the morning on clear '
        'days.',
    gettingThere:
        'Bus from Dhaka to Panchagarh (about 10–12 hours), or fly to '
        'Saidpur and continue by road.',
    travelTip:
        'The peaks are only visible when the sky is clear. Plan a few '
        'mornings and check the haze forecast.',
    imageAsset: 'assets/destinations/tetulia.jpg',
    placeholderColor: Color(0xFF2B251F),
    credit: PhotoCredit(
      author: 'Sajjad hossain photography',
      license: 'CC BY-SA 4.0',
      sourceUrl: 'https://commons.wikimedia.org/wiki/File:Kanchenjunga_view_from_Bangladesh.jpg',
    ),
    category: TripCategory.mountain,
    tripDestination: 'Tetulia, Panchagarh',
    searchTerms: ['tetulia', 'panchagarh', 'kanchenjunga', 'kanchanjungha'],
  ),
  FeaturedDestination(
    id: 'sajek',
    name: 'Sajek Valley',
    location: 'Baghaichhari, Rangamati · Chattogram Division',
    tagline: 'Wake up above a sea of clouds.',
    description:
        'High on a ridge in the Chittagong Hill Tracts, Sajek Valley looks '
        'out over endless hills that fill with cloud in the rainy season. '
        'Stay in a hilltop cottage, catch sunrise from Konglak Para and meet '
        'the Lushai and Tripura communities who live along the ridge.',
    highlights: [
      'Sea of clouds',
      'Konglak Para sunrise',
      'Ruilui Para',
      'Hilltop cottages',
    ],
    bestTime:
        'June to November for clouds; December to February for clear, '
        'cool views.',
    gettingThere:
        'Bus to Khagrachari, then a jeep ("chander gari") via Dighinala. '
        'Vehicles travel in escorted convoys at set times.',
    travelTip:
        'Book a cottage before you go on weekends and holidays; the ridge '
        'fills up quickly.',
    imageAsset: 'assets/destinations/sajek.jpg',
    placeholderColor: Color(0xFF283843),
    credit: PhotoCredit(
      author: 'G.B. G.Son',
      license: 'CC BY-SA 4.0',
      sourceUrl:
          'https://commons.wikimedia.org/wiki/File:Sajek_Valley_20161205.jpg',
    ),
    category: TripCategory.mountain,
    tripDestination: 'Sajek Valley, Rangamati',
    searchTerms: ['sajek'],
  ),
];

FeaturedDestination? featuredDestinationById(String id) {
  for (final d in featuredDestinations) {
    if (d.id == id) return d;
  }
  return null;
}
