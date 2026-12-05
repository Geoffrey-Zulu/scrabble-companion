/// The standard English Scrabble tile set (used by both NWL and CSW play).
abstract final class TileSet {
  static const rackSize = 7;
  static const blankCount = 2;

  /// Letter → number of tiles in the bag (blanks excluded).
  static const distribution = <String, int>{
    'A': 9,
    'B': 2,
    'C': 2,
    'D': 4,
    'E': 12,
    'F': 2,
    'G': 3,
    'H': 2,
    'I': 9,
    'J': 1,
    'K': 1,
    'L': 4,
    'M': 2,
    'N': 6,
    'O': 8,
    'P': 2,
    'Q': 1,
    'R': 6,
    'S': 4,
    'T': 6,
    'U': 4,
    'V': 2,
    'W': 2,
    'X': 1,
    'Y': 2,
    'Z': 1,
  };

  /// Letter → face value. Blanks (`?`) are worth 0.
  static const values = <String, int>{
    'A': 1,
    'B': 3,
    'C': 3,
    'D': 2,
    'E': 1,
    'F': 4,
    'G': 2,
    'H': 4,
    'I': 1,
    'J': 8,
    'K': 5,
    'L': 1,
    'M': 3,
    'N': 1,
    'O': 1,
    'P': 3,
    'Q': 10,
    'R': 1,
    'S': 1,
    'T': 1,
    'U': 1,
    'V': 4,
    'W': 4,
    'X': 8,
    'Y': 4,
    'Z': 10,
  };

  /// 100 tiles: 98 letters + 2 blanks.
  static final int total =
      distribution.values.fold(0, (sum, n) => sum + n) + blankCount;

  /// Sum of face values (no premium squares). Unknown characters and blanks
  /// count 0.
  static int valueOf(String letters) {
    var sum = 0;
    for (final code in letters.toUpperCase().codeUnits) {
      sum += values[String.fromCharCode(code)] ?? 0;
    }
    return sum;
  }
}
