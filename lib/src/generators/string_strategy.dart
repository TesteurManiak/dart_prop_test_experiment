import 'dart:convert' show jsonEncode;
import 'dart:math' show Random, min;

import 'shrinkable.dart';
import 'strategy.dart';

class _ResolvedCharset {
  _ResolvedCharset({
    required this.allRunes,
    required this.singleUnitRunes,
    required this.doubleUnitRunes,
    required this.whitespaceRunes,
    required this.weightedCategories,
    required this.totalCategoryWeight,
    required this.rankByRune,
    required this.hasAsciiSpace,
  });

  final List<int> allRunes;
  final List<int> singleUnitRunes;
  final List<int> doubleUnitRunes;
  final List<int> whitespaceRunes;
  final List<({List<int> runes, int weight})> weightedCategories;
  final int totalCategoryWeight;
  final Map<int, int> rankByRune;
  final bool hasAsciiSpace;

  int pickRune(Random rand, {required int maxCodeUnits}) {
    if (maxCodeUnits == 1) {
      return singleUnitRunes[rand.nextInt(singleUnitRunes.length)];
    }

    var roll = rand.nextInt(totalCategoryWeight);
    for (final category in weightedCategories) {
      if (roll < category.weight) {
        return category.runes[rand.nextInt(category.runes.length)];
      }
      roll -= category.weight;
    }

    return allRunes[rand.nextInt(allRunes.length)];
  }

  int pickWhitespaceRune(Random rand, {required int maxCodeUnits}) {
    if (hasAsciiSpace && rand.nextBool()) {
      return 0x20;
    }
    if (maxCodeUnits == 1) {
      final singleUnitWhitespace = [
        for (final rune in whitespaceRunes)
          if (rune <= 0xFFFF) rune,
      ];
      if (singleUnitWhitespace.isNotEmpty) {
        return singleUnitWhitespace[rand.nextInt(singleUnitWhitespace.length)];
      }
      return singleUnitRunes[rand.nextInt(singleUnitRunes.length)];
    }
    return whitespaceRunes[rand.nextInt(whitespaceRunes.length)];
  }
}

class const StringStrategy({
  final int minLength = 0,
  final int maxLength = 100,
  final String? charset,
  final bool includeWhitespace = true,
  final bool includePunctuation = true,
  final bool includeUnicode = true,
}) extends TestStrategy<String> {
  this
    : assert(
        minLength <= maxLength,
        'minLength should not be greater than maxLength',
      ),
      assert(minLength >= 0, 'minLength should not be negative'),
      assert(maxLength >= 0, 'maxLength should not be negative'),
      assert(
        charset == null || charset.length > 0,
        'charset must not be empty',
      );

  const new alphanumeric({int minLength = 0, int maxLength = 100})
    : this(
        minLength: minLength,
        maxLength: maxLength,
        includeWhitespace: false,
        includePunctuation: false,
        includeUnicode: false,
      );

  const new ascii({
    int minLength = 0,
    int maxLength = 100,
    bool includeWhitespace = true,
    bool includePunctuation = true,
  }) : this(
         minLength: minLength,
         maxLength: maxLength,
         includeWhitespace: includeWhitespace,
         includePunctuation: includePunctuation,
         includeUnicode: false,
       );

  static const asciiLowercase = 'abcdefghijklmnopqrstuvwxyz';
  static const asciiUppercase = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  static const digits = '0123456789';
  static const alphanumericChars = '$asciiLowercase$asciiUppercase$digits';
  static const asciiWhitespace = ' \t\n';
  static const asciiPunctuation = r'''!@#$%^&*()-_=+[]{};:'",.<>/?\|`~''';
  static const asciiPrintable = '$alphanumericChars $asciiPunctuation';
  static const unicodeWhitespace = '\u00A0\u2003';
  static const unicodeSupplement =
      'éèêëàâäñüößçøåÆØŒ'
      '¡¿£€¥¢©®™±×÷≠≤≥∞✓★—…'
      'αβγΩЖЯ漢字日本語العربيةहिन्दी'
      '😀🚀🎉👍🔥💡🧪';

  static const Set<int> _knownWhitespaceRunes = {
    0x09, // \t
    0x0A, // \n
    0x0B, // \v
    0x0C, // \f
    0x0D, // \r
    0x20, // space
    0x85, // NEL
    0x00A0, // NBSP
    0x1680,
    0x2000,
    0x2001,
    0x2002,
    0x2003,
    0x2004,
    0x2005,
    0x2006,
    0x2007,
    0x2008,
    0x2009,
    0x200A,
    0x2028,
    0x2029,
    0x202F,
    0x205F,
    0x3000,
  };

  static final Map<(String?, bool, bool, bool), _ResolvedCharset>
  _charsetCache = {};

  static bool _isSurrogate(int codeUnit) =>
      codeUnit >= 0xD800 && codeUnit <= 0xDFFF;

  static int _utf16Length(int rune) => rune > 0xFFFF ? 2 : 1;

  static bool _containsUnpairedSurrogate(String input) {
    final units = input.codeUnits;
    for (var i = 0; i < units.length; i++) {
      final unit = units[i];
      if (unit >= 0xD800 && unit <= 0xDBFF) {
        if (i + 1 >= units.length ||
            units[i + 1] < 0xDC00 ||
            units[i + 1] > 0xDFFF) {
          return true;
        }
        i++;
      } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
        return true;
      }
    }
    return false;
  }

  _ResolvedCharset get _resolved {
    final key = (
      charset,
      includeWhitespace,
      includePunctuation,
      includeUnicode,
    );
    final cached = _charsetCache[key];
    if (cached != null) {
      return cached;
    }

    final resolved = _buildResolvedCharset(
      charset: charset,
      includeWhitespace: includeWhitespace,
      includePunctuation: includePunctuation,
      includeUnicode: includeUnicode,
    );
    if (_charsetCache.length >= 64) {
      _charsetCache.clear();
    }
    _charsetCache[key] = resolved;
    return resolved;
  }

  static _ResolvedCharset _buildResolvedCharset({
    required String? charset,
    required bool includeWhitespace,
    required bool includePunctuation,
    required bool includeUnicode,
  }) {
    final allRunes = <int>[];
    final seen = <int>{};
    final weightedCategories = <({List<int> runes, int weight})>[];

    List<int> addUniqueRunes(String source) {
      final bucket = <int>[];
      for (final rune in source.runes) {
        if (seen.add(rune)) {
          allRunes.add(rune);
          bucket.add(rune);
        }
      }
      return bucket;
    }

    if (charset != null) {
      if (charset.isEmpty) {
        throw ArgumentError.value(charset, 'charset', 'must not be empty');
      }
      if (_containsUnpairedSurrogate(charset)) {
        throw ArgumentError.value(
          charset,
          'charset',
          'must not contain unpaired UTF-16 surrogates',
        );
      }
      final customRunes = addUniqueRunes(charset);
      weightedCategories.add((runes: customRunes, weight: 100));
    } else {
      final baseRunes = addUniqueRunes(alphanumericChars);
      weightedCategories.add((runes: baseRunes, weight: 50));

      if (includeWhitespace) {
        final wsSource = includeUnicode
            ? '$asciiWhitespace$unicodeWhitespace'
            : asciiWhitespace;
        final wsRunes = addUniqueRunes(wsSource);
        if (wsRunes.isNotEmpty) {
          weightedCategories.add((runes: wsRunes, weight: 15));
        }
      }

      if (includePunctuation) {
        final punctRunes = addUniqueRunes(asciiPunctuation);
        if (punctRunes.isNotEmpty) {
          weightedCategories.add((runes: punctRunes, weight: 15));
        }
      }

      if (includeUnicode) {
        // Place BMP Unicode runes before supplementary (2-unit) runes so
        // shrinking naturally prefers single-code-unit characters.
        final bmpUnicode = StringBuffer();
        final supplementaryUnicode = StringBuffer();
        for (final rune in unicodeSupplement.runes) {
          if (rune <= 0xFFFF) {
            bmpUnicode.writeCharCode(rune);
          } else {
            supplementaryUnicode.writeCharCode(rune);
          }
        }
        final unicodeRunes = [
          ...addUniqueRunes(bmpUnicode.toString()),
          ...addUniqueRunes(supplementaryUnicode.toString()),
        ];
        if (unicodeRunes.isNotEmpty) {
          weightedCategories.add((runes: unicodeRunes, weight: 20));
        }
      }
    }

    final singleUnitRunes = <int>[];
    final doubleUnitRunes = <int>[];
    final whitespaceRunes = <int>[];
    final rankByRune = <int, int>{};

    for (var i = 0; i < allRunes.length; i++) {
      final rune = allRunes[i];
      rankByRune[rune] = i;
      if (rune <= 0xFFFF) {
        singleUnitRunes.add(rune);
      } else {
        doubleUnitRunes.add(rune);
      }
      if (_knownWhitespaceRunes.contains(rune)) {
        whitespaceRunes.add(rune);
      }
    }

    var totalWeight = 0;
    for (final category in weightedCategories) {
      totalWeight += category.weight;
    }

    return _ResolvedCharset(
      allRunes: allRunes,
      singleUnitRunes: singleUnitRunes,
      doubleUnitRunes: doubleUnitRunes,
      whitespaceRunes: whitespaceRunes,
      weightedCategories: weightedCategories,
      totalCategoryWeight: totalWeight,
      rankByRune: rankByRune,
      hasAsciiSpace: rankByRune.containsKey(0x20),
    );
  }

  static void _validateLengthCompatibility({
    required int minLength,
    required int maxLength,
    required _ResolvedCharset resolved,
  }) {
    if (resolved.singleUnitRunes.isEmpty) {
      final firstEven = minLength.isEven ? minLength : minLength + 1;
      final lastEven = maxLength.isEven ? maxLength : maxLength - 1;
      if (firstEven > lastEven) {
        throw ArgumentError(
          'Cannot generate strings with UTF-16 length in [$minLength, $maxLength] '
          'when charset contains only supplementary (2-code-unit) characters.',
        );
      }
    }
  }

  int _pickTargetLength(Random rand, _ResolvedCharset resolved) {
    if (resolved.singleUnitRunes.isEmpty) {
      final firstEven = minLength.isEven ? minLength : minLength + 1;
      final lastEven = maxLength.isEven ? maxLength : maxLength - 1;
      final evenCount = ((lastEven - firstEven) ~/ 2) + 1;
      if (evenCount == 1) {
        return firstEven;
      }
      final roll = rand.nextInt(100);
      if (roll < 10) {
        return firstEven;
      }
      if (roll < 20) {
        return lastEven;
      }
      return firstEven + (rand.nextInt(evenCount) * 2);
    }

    return pickBiasedLength(rand, minLength, maxLength);
  }

  void _writeRandomRunes(
    StringBuffer buffer,
    Random rand,
    _ResolvedCharset resolved,
    int targetCodeUnits,
  ) {
    var remaining = targetCodeUnits;
    while (remaining > 0) {
      final rune = resolved.pickRune(rand, maxCodeUnits: remaining);
      buffer.writeCharCode(rune);
      remaining -= _utf16Length(rune);
    }
  }

  void _writeWhitespaceRunes(
    StringBuffer buffer,
    Random rand,
    _ResolvedCharset resolved,
    int targetCodeUnits,
  ) {
    var remaining = targetCodeUnits;
    while (remaining > 0) {
      final rune = resolved.pickWhitespaceRune(rand, maxCodeUnits: remaining);
      buffer.writeCharCode(rune);
      remaining -= _utf16Length(rune);
    }
  }

  @override
  Iterable<Shrinkable<String>> get edgeCases sync* {
    final resolved = _resolved;
    _validateLengthCompatibility(
      minLength: minLength,
      maxLength: maxLength,
      resolved: resolved,
    );

    final seen = <String>{};
    final int minValidLength;
    final int maxValidLength;
    if (resolved.singleUnitRunes.isEmpty) {
      minValidLength = minLength.isEven ? minLength : minLength + 1;
      maxValidLength = maxLength.isEven ? maxLength : maxLength - 1;
    } else {
      minValidLength = minLength;
      maxValidLength = maxLength;
    }

    final simplestRune = resolved.singleUnitRunes.isNotEmpty
        ? resolved.singleUnitRunes.first
        : resolved.doubleUnitRunes.first;
    final simplestUnits = _utf16Length(simplestRune);

    String repeatSimplest(int targetLength) {
      if (targetLength == 0) {
        return '';
      }
      final count = targetLength ~/ simplestUnits;
      return String.fromCharCodes(List.filled(count, simplestRune));
    }

    Shrinkable<String>? takeUnique(String candidate) {
      if (!seen.add(candidate)) {
        return null;
      }
      return Shrinkable.fromValue(candidate, shrink);
    }

    // 1. Minimal valid length string.
    final minEdge = takeUnique(repeatSimplest(minValidLength));
    if (minEdge != null) {
      yield minEdge;
    }

    // 2. Single common whitespace characters if allowed by charset and bounds.
    if (minLength <= 1 && 1 <= maxLength) {
      for (final wsRune in const [0x20, 0x0A, 0x09]) {
        if (resolved.rankByRune.containsKey(wsRune)) {
          final wsEdge = takeUnique(String.fromCharCode(wsRune));
          if (wsEdge != null) {
            yield wsEdge;
          }
        }
      }
    }

    // 3. First supplementary Unicode rune (2 UTF-16 code units).
    if (resolved.doubleUnitRunes.isNotEmpty &&
        minLength <= 2 &&
        2 <= maxLength) {
      final emojiEdge = takeUnique(
        String.fromCharCode(resolved.doubleUnitRunes.first),
      );
      if (emojiEdge != null) {
        yield emojiEdge;
      }
    }

    // 4. Maximum valid length string when longer than minLength.
    if (maxValidLength > minLength) {
      final maxEdge = takeUnique(repeatSimplest(maxValidLength));
      if (maxEdge != null) {
        yield maxEdge;
      }
    }

    // 5. Leading and trailing space-padded string at maxLength.
    if (resolved.rankByRune.containsKey(0x20) &&
        resolved.singleUnitRunes.isNotEmpty &&
        maxLength >= 3 &&
        minLength <= maxLength) {
      final innerChar = String.fromCharCode(resolved.singleUnitRunes.first);
      final padded = ' ${innerChar * (maxLength - 2)} ';
      final paddedEdge = takeUnique(padded);
      if (paddedEdge != null) {
        yield paddedEdge;
      }
    }
  }

  @override
  String generate(Random rand) {
    final resolved = _resolved;
    _validateLengthCompatibility(
      minLength: minLength,
      maxLength: maxLength,
      resolved: resolved,
    );

    final targetLength = _pickTargetLength(rand, resolved);
    if (targetLength == 0) {
      return '';
    }

    final buffer = StringBuffer();
    final canGenerateWhitespace =
        resolved.whitespaceRunes.isNotEmpty &&
        (resolved.singleUnitRunes.isNotEmpty || targetLength.isEven);

    if (canGenerateWhitespace) {
      final mode = rand.nextInt(100);
      if (mode < 8) {
        _writeWhitespaceRunes(buffer, rand, resolved, targetLength);
        return buffer.toString();
      }
      if (mode < 28) {
        final maxPad = min(3, targetLength);
        final padKind = rand.nextInt(3); // 0: leading, 1: trailing, 2: both
        var leadingUnits = 0;
        var trailingUnits = 0;

        if (padKind == 0) {
          leadingUnits = 1 + rand.nextInt(maxPad);
        } else if (padKind == 1) {
          trailingUnits = 1 + rand.nextInt(maxPad);
        } else if (targetLength >= 2) {
          final maxSide = min(2, targetLength ~/ 2);
          leadingUnits = 1 + rand.nextInt(maxSide);
          trailingUnits = 1 + rand.nextInt(maxSide);
        } else {
          leadingUnits = 1;
        }

        if (resolved.singleUnitRunes.isEmpty) {
          if (leadingUnits.isOdd) leadingUnits--;
          if (trailingUnits.isOdd) trailingUnits--;
        }

        final middleUnits = targetLength - leadingUnits - trailingUnits;
        if (middleUnits >= 0) {
          _writeWhitespaceRunes(buffer, rand, resolved, leadingUnits);
          _writeRandomRunes(buffer, rand, resolved, middleUnits);
          _writeWhitespaceRunes(buffer, rand, resolved, trailingUnits);
          return buffer.toString();
        }
      }
    }

    _writeRandomRunes(buffer, rand, resolved, targetLength);
    return buffer.toString();
  }

  @override
  Iterable<String> shrink(String value) sync* {
    if (value.length < minLength || value.length > maxLength) {
      return;
    }
    if (_containsUnpairedSurrogate(value)) {
      return;
    }

    final resolved = _resolved;
    final runes = value.runes.toList(growable: false);
    final seen = <String>{value};

    if (value.length > minLength) {
      // Try truncating directly to the shortest valid rune-aligned prefix.
      final prefixBuffer = StringBuffer();
      var prefixUnits = 0;
      for (final rune in runes) {
        if (prefixUnits >= minLength) {
          break;
        }
        prefixBuffer.writeCharCode(rune);
        prefixUnits += _utf16Length(rune);
      }
      if (prefixUnits >= minLength && prefixUnits < value.length) {
        final minimalPrefix = prefixBuffer.toString();
        if (seen.add(minimalPrefix)) {
          yield minimalPrefix;
        }
      }

      // Binary-halving chunk deletion over full Unicode scalar values (runes)
      // so surrogate pairs are never split.
      var chunk = runes.length ~/ 2;
      if (chunk == 0) {
        chunk = 1;
      }
      while (chunk > 0) {
        if (chunk <= runes.length) {
          for (var i = 0; i + chunk <= runes.length; i++) {
            var removedUnits = 0;
            for (var k = i; k < i + chunk; k++) {
              removedUnits += _utf16Length(runes[k]);
            }
            final candidateUnits = value.length - removedUnits;
            if (candidateUnits >= minLength && candidateUnits < value.length) {
              final candidateBuffer = StringBuffer();
              for (var k = 0; k < i; k++) {
                candidateBuffer.writeCharCode(runes[k]);
              }
              for (var k = i + chunk; k < runes.length; k++) {
                candidateBuffer.writeCharCode(runes[k]);
              }
              final candidate = candidateBuffer.toString();
              if (seen.add(candidate)) {
                yield candidate;
              }
            }
          }
        }
        chunk ~/= 2;
      }
    }

    // Simplify individual runes toward earlier (simpler) runes in allRunes
    // without ever increasing the total UTF-16 code unit length.
    for (var i = 0; i < runes.length; i++) {
      final currentRune = runes[i];
      if (_isSurrogate(currentRune)) {
        continue;
      }
      final currentUnits = _utf16Length(currentRune);
      final charIndex =
          resolved.rankByRune[currentRune] ?? resolved.allRunes.length;
      if (charIndex <= 0) {
        continue;
      }

      var diff = charIndex;
      while (diff != 0) {
        final targetIndex = charIndex - diff;
        if (targetIndex >= 0 && targetIndex < resolved.allRunes.length) {
          final replacementRune = resolved.allRunes[targetIndex];
          final replacementUnits = _utf16Length(replacementRune);

          if (replacementUnits <= currentUnits) {
            final newLength = value.length - currentUnits + replacementUnits;
            if (newLength >= minLength && newLength <= maxLength) {
              final candidate = _replaceRuneAt(
                runes,
                i,
                replacementRune,
                repeat: 1,
              );
              if (seen.add(candidate)) {
                yield candidate;
              }
            }
            if (currentUnits == 2 &&
                replacementUnits == 1 &&
                value.length >= minLength &&
                value.length <= maxLength) {
              // Also try replacing a 2-unit supplementary rune with two copies
              // of a 1-unit rune to preserve exact UTF-16 length (e.g.,
              // 'a😀' -> 'aaa' when failure requires length >= 3) while
              // strictly reducing supplementary runes.
              final candidate = _replaceRuneAt(
                runes,
                i,
                replacementRune,
                repeat: 2,
              );
              if (seen.add(candidate)) {
                yield candidate;
              }
            }
          }
        }
        diff ~/= 2;
      }
    }
  }

  static String _replaceRuneAt(
    List<int> runes,
    int index,
    int replacementRune, {
    required int repeat,
  }) {
    final buffer = StringBuffer();
    for (var k = 0; k < index; k++) {
      buffer.writeCharCode(runes[k]);
    }
    for (var r = 0; r < repeat; r++) {
      buffer.writeCharCode(replacementRune);
    }
    for (var k = index + 1; k < runes.length; k++) {
      buffer.writeCharCode(runes[k]);
    }
    return buffer.toString();
  }

  @override
  String describeValue(String value) => jsonEncode(value);
}

TestStrategy<String> stringStrategy({
  int minLength = 0,
  int maxLength = 100,
  String? charset,
  bool includeWhitespace = true,
  bool includePunctuation = true,
  bool includeUnicode = true,
}) {
  if (minLength > maxLength) {
    throw ArgumentError('minLength should not be greater than maxLength');
  }
  if (minLength < 0) {
    throw ArgumentError('minLength should not be negative');
  }
  if (maxLength < 0) {
    throw ArgumentError('maxLength should not be negative');
  }
  if (charset != null && charset.isEmpty) {
    throw ArgumentError.value(charset, 'charset', 'must not be empty');
  }

  final strategy = StringStrategy(
    minLength: minLength,
    maxLength: maxLength,
    charset: charset,
    includeWhitespace: includeWhitespace,
    includePunctuation: includePunctuation,
    includeUnicode: includeUnicode,
  );
  // Eagerly validate charset and UTF-16 length bounds on factory call.
  StringStrategy._validateLengthCompatibility(
    minLength: minLength,
    maxLength: maxLength,
    resolved: strategy._resolved,
  );
  return strategy;
}

/// Picks a length in `[minLength, maxLength]` biased toward boundary and short
/// lengths (5% [minLength], 5% [maxLength], 15% short span, 75% uniform).
int pickBiasedLength(Random rand, int minLength, int maxLength) {
  if (minLength >= maxLength) {
    return minLength;
  }

  final roll = rand.nextInt(100);
  if (roll < 5) {
    return minLength;
  }
  if (roll < 10) {
    return maxLength;
  }
  if (roll < 25) {
    final smallSpan = min(8, maxLength - minLength);
    return minLength + rand.nextInt(smallSpan + 1);
  }
  return minLength + rand.nextInt(maxLength - minLength + 1);
}

/// Generates a string of exact UTF-16 [length] from [charset] using
/// [StringStrategy]'s cached charset resolver.
String generateFromCharset(Random rand, String charset, int length) =>
    StringStrategy(
      minLength: length,
      maxLength: length,
      charset: charset,
      includeWhitespace: false,
    ).generate(rand);
