class SeededRandom {
  SeededRandom(int seed) : _state = seed & 0x7fffffff {
    if (_state == 0) {
      _state = 1;
    }
  }

  int _state;

  int nextInt(int max) {
    if (max <= 0) {
      return 0;
    }
    _state = (_state * 1103515245 + 12345) & 0x7fffffff;
    return _state % max;
  }

  double nextDouble() {
    return nextInt(0x7fffffff) / 0x7fffffff;
  }

  bool chance(double probability) {
    return nextDouble() < probability;
  }

  T pick<T>(List<T> values) {
    return values[nextInt(values.length)];
  }
}

