class Friend {
  Friend({
    required this.id,
    required this.displayName,
    required this.email,
    this.friendshipId,
  });

  /// The friend's USER id. This is what an assignment points at, so it is
  /// the one that matters for splits.
  final String id;

  final String displayName;

  /// The addressable identity — the only field that resolves a person for
  /// sharing. Display names are not unique and never resolve anybody.
  final String email;

  /// The FRIENDSHIP row's id, which is what removing one addresses. Null for
  /// a person found by email search who is not a friend — and that is fine,
  /// because sharing never required friendship in the first place.
  final String? friendshipId;
}
