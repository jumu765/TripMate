// Labels for Explore Bangladesh destination pages in English and Bangla.
//
// Only destination-related pages use these. The rest of TripMate stays in
// English, as before.

import 'data/explore_models.dart';

class ExploreStrings {
  const ExploreStrings._(this.lang);

  static const en = ExploreStrings._(ExploreLang.en);
  static const bn = ExploreStrings._(ExploreLang.bn);

  static ExploreStrings of(ExploreLang lang) =>
      lang == ExploreLang.bn ? bn : en;

  final ExploreLang lang;
  bool get _b => lang == ExploreLang.bn;

  String get languageLabel => _b ? 'ভাষা' : 'Language';
  String get introduction => _b ? 'পরিচিতি' : 'Introduction';
  String get history => _b ? 'ইতিহাস' : 'History';
  String get whyFamous => _b ? 'কেন বিখ্যাত' : 'Why it is famous';
  String get bestTime => _b ? 'ভ্রমণের উপযুক্ত সময়' : 'Best time to visit';
  String get activities =>
      _b ? 'কার্যক্রম ও অভিজ্ঞতা' : 'Activities & experiences';
  String get attractions =>
      _b ? 'দর্শনীয় ও আশেপাশের স্থান' : 'Nearby attractions';
  String get distanceNote => _b
      ? 'দূরত্বগুলো মানচিত্রের স্থানাঙ্ক থেকে সরলরেখায় আনুমানিক হিসাব। '
            'সড়কপথে দূরত্ব বেশি।'
      : 'Distances are straight-line estimates from map coordinates. '
            'Road distances are longer.';
  String get distanceUnavailable =>
      _b ? 'দূরত্ব জানা নেই' : 'Distance not available';
  String get transport => _b ? 'কীভাবে যাবেন' : 'Getting there';
  String get stay => _b ? 'কোথায় থাকবেন' : 'Where to stay';
  String get food => _b ? 'স্থানীয় খাবার ও সংস্কৃতি' : 'Local food & culture';
  String get budget => _b ? 'আনুমানিক খরচ' : 'Estimated budget';
  String get noPrices => _b
      ? 'ট্রিপমেট এই গন্তব্যের কোনো দাম দেখায় না।'
      : 'TripMate does not list prices for this destination.';
  String get openBudget =>
      _b ? 'বাজেট হিসাবকারী খুলুন' : 'Open the budget estimator';
  String get safety =>
      _b ? 'নিরাপত্তা ও ভ্রমণ পরামর্শ' : 'Safety & travel tips';
  String get map => _b ? 'মানচিত্র ও অবস্থান' : 'Map & location';
  String get shares => _b ? 'আপনার ট্রিপে শেয়ার করা' : 'Shared in your trips';
  String get sources =>
      _b ? 'তথ্যসূত্র ও ছবির কৃতিত্ব' : 'Sources & photo credits';
  String get addToItinerary => _b ? 'ভ্রমণসূচিতে যোগ করুন' : 'Add to itinerary';
  String get shareWithTrip => _b ? 'ট্রিপে শেয়ার করুন' : 'Share with trip';
  String get budgetEstimator => _b ? 'বাজেট হিসাবকারী' : 'Budget estimator';
  String get about => _b ? 'বিবরণ' : 'About';
  String get location => _b ? 'অবস্থান' : 'Location';
  String get partOf => _b ? 'যে গন্তব্যের অংশ' : 'Part of';

  String division(String name) => _b ? '$name বিভাগ' : '$name Division';
  String planTrip(String name) =>
      _b ? '$name ভ্রমণের পরিকল্পনা করুন' : 'Plan a trip to $name';
  String photoCredit(String credit) => _b ? 'ছবি: $credit' : 'Photo: $credit';

  /// Shown instead of a section whose Bangla text does not exist yet.
  String get unavailable => _b
      ? 'এই অংশের বাংলা তথ্য এখনো পাওয়া যায়নি। ইংরেজিতে পড়তে উপরের '
            '"English" বেছে নিন।'
      : 'This content is not available in English.';

  /// Shown once under the language selector in Bangla.
  String get translationNote => _b
      ? 'বাংলা লেখা উল্লিখিত উৎসের ইংরেজি তথ্য থেকে অনূদিত; নতুন কোনো তথ্য '
            'যোগ করা হয়নি। স্থানের নাম ও তথ্য ভ্রমণের আগে স্থানীয়ভাবে যাচাই করুন।'
      : '';

  String get notVerified => _b
      ? 'এই গাইড এখনো সরেজমিনে যাচাই করা হয়নি। উৎসভিত্তিক লেখা নিচের '
            'উৎসগুলো থেকে নেওয়া; বাকি পরামর্শ সাধারণ ও যাচাই না করা।'
      : 'This guide has not yet been verified on the ground. Sourced text is '
            'quoted from the sources below; other guidance is general and '
            'unverified.';
  String lastVerified(String date) =>
      _b ? 'সর্বশেষ যাচাই: $date' : 'Last verified on $date.';

  // Trust labels.
  String verifiedOn(String? date) => _b
      ? 'যাচাইকৃত${date == null ? '' : ' ($date)'}'
      : 'Verified${date == null ? '' : ' on $date'}';
  String citedFrom(String? publisher, String? retrieved, String? license) {
    final who = publisher ?? (_b ? 'উল্লিখিত উৎস' : 'a cited source');
    final when = retrieved == null
        ? ''
        : (_b ? ', সংগ্রহ: $retrieved' : ', retrieved $retrieved');
    final lic = license == null ? '' : ' · $license';
    return _b ? 'উৎস: $who$when$lic' : 'From $who$when$lic';
  }

  String get unverifiedGuidance => _b
      ? 'যাচাই না করা সাধারণ পরামর্শ। ভ্রমণের আগে স্থানীয়ভাবে নিশ্চিত হয়ে নিন।'
      : 'Unverified general guidance. Check locally before you travel.';

  // Location panel.
  String noCoordinates(String name) => _b
      ? '$name-এর স্থানাঙ্ক আমাদের উৎসগুলোতে এখনো পাওয়া যায়নি।'
      : 'Coordinates for $name are not available from our sources yet.';
  String positionOf(String name) =>
      _b ? 'বাংলাদেশে $name-এর অবস্থান' : 'Position of $name within Bangladesh';
  String get positionCaption => _b
      ? 'বাংলাদেশের মধ্যে অবস্থান (অন্যান্য গন্তব্য ছোট বিন্দুতে দেখানো)।'
      : 'Position within Bangladesh (other guide destinations shown in grey).';
  String get copyCoordinates => _b ? 'স্থানাঙ্ক কপি করুন' : 'Copy coordinates';
  String get coordinatesCopied =>
      _b ? 'স্থানাঙ্ক কপি হয়েছে' : 'Coordinates copied';
  String get openInMaps => _b ? 'মানচিত্রে খুলুন' : 'Open in Maps';
}
