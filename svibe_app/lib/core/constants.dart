class AppConstants {
  static const String appName = 'Svibe';
  static const String apiBaseUrl = 'http://localhost:8000/api/v1';

  static const double defaultLat = 13.7563;
  static const double defaultLon = 100.5018;

  static const List<String> occasions = [
    'casual',
    'work',
    'date_night',
    'formal_event',
    'sport',
  ];

  static const List<String> weatherOptions = [
    'auto',
    'hot',
    'warm',
    'mild',
    'cold',
  ];

  static const List<String> categories = [
    'tops',
    'bottoms',
    'outerwear',
    'all-body',
    'shoes',
    'bags',
    'hats',
    'jewellery',
    'sunglasses',
    'scarves',
    'belts',
    'watches',
    'ties',
    'accessories',
  ];
}
