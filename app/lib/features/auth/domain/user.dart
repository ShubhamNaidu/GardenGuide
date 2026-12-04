class User {
  const User({
    required this.id,
    required this.email,
    required this.name,
    this.location,
    this.hasPets = false,
    this.experienceLevel = 'beginner',
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
        id: json['id'] as int,
        email: json['email'] as String,
        name: json['name'] as String,
        location: json['location'] as String?,
        hasPets: json['has_pets'] as bool? ?? false,
        experienceLevel: json['experience_level'] as String? ?? 'beginner',
      );

  final int id;
  final String email;
  final String name;
  final String? location;
  final bool hasPets;
  final String experienceLevel;

  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }
}
