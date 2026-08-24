class AppUser {
  AppUser({
    required this.uid,
    required this.email,
    required this.displayName,
    this.avatarUrl,
    required this.monthlyBudget,
  });

  final String uid;
  final String email;
  final String displayName;
  final String? avatarUrl;
  final double monthlyBudget;

  AppUser copyWith({
    String? displayName,
    String? avatarUrl,
    double? monthlyBudget,
  }) {
    return AppUser(
      uid: uid,
      email: email,
      displayName: displayName ?? this.displayName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      monthlyBudget: monthlyBudget ?? this.monthlyBudget,
    );
  }
}
