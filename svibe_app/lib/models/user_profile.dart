class UserProfile {
  final String uid;
  final String? displayName;
  final String? photoUrl;
  final String? season;
  final double? seasonConfidence;
  final Map<String, dynamic> preferences;

  UserProfile({
    required this.uid,
    this.displayName,
    this.photoUrl,
    this.season,
    this.seasonConfidence,
    this.preferences = const {},
  });

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'displayName': displayName,
      'photoUrl': photoUrl,
      'season': season,
      'seasonConfidence': seasonConfidence,
      'preferences': preferences,
    };
  }

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    return UserProfile(
      uid: map['uid'] as String? ?? '',
      displayName: map['displayName'] as String?,
      photoUrl: map['photoUrl'] as String?,
      season: map['season'] as String?,
      seasonConfidence: (map['seasonConfidence'] as num?)?.toDouble(),
      preferences: map['preferences'] as Map<String, dynamic>? ?? {},
    );
  }
}
