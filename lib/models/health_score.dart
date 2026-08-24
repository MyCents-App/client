/// A single factor that feeds into the overall [FinancialHealthScore],
/// e.g. "Budget Adherence" or "Spending Consistency".
class HealthScoreMetric {
  HealthScoreMetric({
    required this.id,
    required this.label,
    required this.score,
    required this.detail,
  });

  final String id;
  final String label;

  /// 0-100.
  final double score;

  /// One-line explanation of why the score landed where it did.
  final String detail;
}

/// A composite "financial health" score for a period, made up of several
/// weighted factors. Computed from the in-memory store — in a real backend
/// this would likely be a dedicated scoring service.
class FinancialHealthScore {
  FinancialHealthScore({required this.overall, required this.metrics});

  /// 0-100 weighted average of [metrics].
  final double overall;
  final List<HealthScoreMetric> metrics;
}

enum HealthScoreTier { excellent, good, fair, needsAttention }

extension HealthScoreTierX on double {
  HealthScoreTier get tier {
    if (this >= 80) return HealthScoreTier.excellent;
    if (this >= 60) return HealthScoreTier.good;
    if (this >= 40) return HealthScoreTier.fair;
    return HealthScoreTier.needsAttention;
  }
}

extension HealthScoreTierLabel on HealthScoreTier {
  String get label => switch (this) {
        HealthScoreTier.excellent => 'Excellent',
        HealthScoreTier.good => 'Good',
        HealthScoreTier.fair => 'Fair',
        HealthScoreTier.needsAttention => 'Needs Attention',
      };
}
