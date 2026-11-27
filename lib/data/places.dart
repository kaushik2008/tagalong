/// A place the "Where" field can suggest. The list below answers at once
/// and works with no server; real places come from Google Places through
/// the places-search Edge Function (Repo.searchPlaces) once it has a key.
/// Free text is always allowed.
class Place {
  const Place(this.name, this.address, this.lat, this.lng);
  final String name;
  final String address;
  final double lat;
  final double lng;
}

const berkeleyPlaces = <Place>[
  Place('Asha Tea House', '2086 Center St', 37.8703, -122.2685),
  Place('Target Berkeley Central', '2187 Shattuck Ave', 37.8690, -122.2678),
  Place('Crossroads Dining Commons', '2415 Bowditch St', 37.8672, -122.2565),
  Place('Recreational Sports Facility', '2301 Bancroft Way', 37.8686, -122.2627),
  Place('Moffitt Library', '4th floor', 37.8726, -122.2607),
  Place('Doe Library', 'UC Berkeley', 37.8722, -122.2594),
  Place('Memorial Glade', 'UC Berkeley', 37.8733, -122.2590),
  Place('Sproul Plaza', 'UC Berkeley', 37.8696, -122.2590),
  Place('Soda Hall', '2551 Hearst Ave', 37.8756, -122.2588),
  Place('Unit 2', '2650 Haste St', 37.8659, -122.2548),
  Place('Foothill', '2700 Hearst Ave', 37.8755, -122.2560),
  Place('Caffe Strada', '2300 College Ave', 37.8691, -122.2546),
  Place('Berkeley Bowl', '2020 Oregon St', 37.8573, -122.2672),
  Place('Trader Joe\'s', '1885 University Ave', 37.8715, -122.2735),
  Place('Cheese Board Pizza', '1512 Shattuck Ave', 37.8800, -122.2695),
  Place('Victory Point Cafe', '1797 Shattuck Ave', 37.8747, -122.2686),
  Place('Kiraku', '2566 Telegraph Ave', 37.8640, -122.2587),
  Place('Mars Mercantile', '2398 Telegraph Ave', 37.8669, -122.2590),
  Place('Downtown Berkeley BART', '2160 Shattuck Ave', 37.8701, -122.2681),
  Place('Downtown Berkeley Farmers\' Market', 'Center St & MLK Jr Way', 37.8697, -122.2729),
  Place('Big C Trailhead', 'Centennial Dr', 37.8747, -122.2484),
  Place('Greek Theatre', '2001 Gayley Rd', 37.8736, -122.2543),
  Place('Haas Pavilion', '115 Haas Pavilion', 37.8694, -122.2622),
  Place('Berkeley Marina', '201 University Ave', 37.8651, -122.3135),
  Place('Indian Rock Park', '950 Indian Rock Ave', 37.8925, -122.2727),
  Place('Ramen Shop', '5812 College Ave, Oakland', 37.8455, -122.2520),
];

/// Up to [limit] places whose name contains [query].
List<Place> suggestPlaces(String query, {int limit = 4}) {
  final q = query.trim().toLowerCase();
  if (q.length < 2) return const [];
  return berkeleyPlaces
      .where((p) => p.name.toLowerCase().contains(q))
      .take(limit)
      .toList();
}
