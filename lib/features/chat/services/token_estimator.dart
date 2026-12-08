class TokenEstimator {
  const TokenEstimator();

  int estimate(String text) {
    if (text.isEmpty) return 0;
    return (text.length / 4).ceil();
  }
}
