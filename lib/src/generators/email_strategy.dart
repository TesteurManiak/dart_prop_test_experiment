import 'dart:math' show Random, max, min;

import 'list_strategy.dart' show ListStrategy;
import 'shrinkable.dart';
import 'strategy.dart';
import 'string_strategy.dart'
    show StringStrategy, generateFromCharset, pickBiasedLength;

/// A [TestStrategy] that generates RFC-compliant email addresses.
///
/// Generated addresses obey RFC 5321, RFC 5322, and DNS (RFC 1035 / RFC 1123)
/// constraints:
///
/// - **Local part** (before `@`): 1 to [maxLocalPartLength] (64) ASCII
///   characters organized as dot-separated non-empty atoms, optionally with
///   `+tag` sub-addressing when [allowSubAddressing] is `true`.
/// - **Domain** (after `@`): 1 to [maxDomainLength] (253) ASCII characters
///   (255 DNS wire-format octets) organized as dot-separated labels of 1 to
///   [maxDomainLabelLength] (63) characters each, with no leading or trailing
///   hyphens. Unless [allowSingleLabelDomain] is `true`, domains contain at
///   least two labels and end in a 2-to-63-letter alphabetic TLD.
/// - **Total length**: At most [maxLength] characters (up to [maxTotalLength],
///   254).
class const EmailStrategy({
  /// The maximum total character length of generated email addresses, up to
  /// [maxTotalLength] (254).
  final int maxLength = maxTotalLength,

  /// Whether `+` sub-addressing (such as `j.doe+sales@example.com`) may appear
  /// in the local part.
  final bool allowSubAddressing = true,

  /// Whether uppercase ASCII letters (`A-Z`) may appear in generated local
  /// parts and domains to exercise case-insensitivity handling.
  final bool allowUppercase = true,

  /// Whether the full RFC 5322 `atext` punctuation set
  /// (`!#$%&'*+-/=?^_`{|}~`) is allowed anywhere inside local-part atoms.
  final bool includeRfcSpecials = false,

  /// Whether single-label domains without a dot (such as `user@localhost`) are
  /// permitted.
  final bool allowSingleLabelDomain = false,
}) extends TestStrategy<String> {
  this
    : assert(
        maxLength <= maxTotalLength,
        'maxLength must not exceed $maxTotalLength',
      ),
      assert(
        allowSingleLabelDomain ? maxLength >= 3 : maxLength >= 6,
        'maxLength is too small to fit a valid email address',
      );

  /// The maximum RFC 5321 length of the local part (before `@`).
  static const int maxLocalPartLength = 64;

  /// The maximum DNS (RFC 1035) length of a single domain label.
  static const int maxDomainLabelLength = 63;

  /// The maximum ASCII text length of a domain name (255 DNS wire octets).
  static const int maxDomainLength = 253;

  /// The maximum RFC 5321 total length of an email address.
  static const int maxTotalLength = 254;

  static const String _rfcSpecialsWithPlus = r"!#$%&'*+-/=?^_`{|}~";
  static const String _rfcSpecialsWithoutPlus = r"!#$%&'*/=?^_`{|}~";

  int get _minTotalLength => allowSingleLabelDomain ? 3 : 6;
  int get _minDomainLength => allowSingleLabelDomain ? 1 : 4;

  String get _letterPool => allowUppercase
      ? '${StringStrategy.asciiLowercase}${StringStrategy.asciiUppercase}'
      : StringStrategy.asciiLowercase;

  String get _alphanumericPool => allowUppercase
      ? StringStrategy.alphanumericChars
      : '${StringStrategy.asciiLowercase}${StringStrategy.digits}';

  String get _practicalLocalPunctuation => allowSubAddressing ? '_-+' : '_-';

  String get _rfcSpecialPool =>
      allowSubAddressing ? _rfcSpecialsWithPlus : _rfcSpecialsWithoutPlus;

  void _validateBounds() {
    if (maxLength > maxTotalLength || maxLength < _minTotalLength) {
      throw ArgumentError.value(
        maxLength,
        'maxLength',
        'must be in [$_minTotalLength, $maxTotalLength]',
      );
    }
  }

  bool _isAllowedLetter(int u) =>
      (u >= 0x61 && u <= 0x7A) || (allowUppercase && u >= 0x41 && u <= 0x5A);

  bool _isAllowedAlnum(int u) =>
      _isAllowedLetter(u) || (u >= 0x30 && u <= 0x39);

  bool _isValid(String value) {
    if (value.length < _minTotalLength ||
        value.length > maxLength ||
        value.length > maxTotalLength) {
      return false;
    }
    final at = value.indexOf('@');
    if (at <= 0 || at != value.lastIndexOf('@')) {
      return false;
    }
    return _isValidLocal(value.substring(0, at)) &&
        _isValidDomain(value.substring(at + 1));
  }

  bool _isValidLocal(String local) {
    if (local.isEmpty || local.length > maxLocalPartLength) {
      return false;
    }
    final specials = _rfcSpecialPool;
    final practicalPunct = _practicalLocalPunctuation;
    for (final atom in local.split('.')) {
      if (atom.isEmpty) {
        return false;
      }
      if (includeRfcSpecials) {
        for (var i = 0; i < atom.length; i++) {
          final u = atom.codeUnitAt(i);
          if (!_isAllowedAlnum(u) && !specials.codeUnits.contains(u)) {
            return false;
          }
        }
      } else {
        if (!_isAllowedAlnum(atom.codeUnitAt(0)) ||
            !_isAllowedAlnum(atom.codeUnitAt(atom.length - 1))) {
          return false;
        }
        var prevWasPunct = false;
        for (var i = 1; i < atom.length - 1; i++) {
          final u = atom.codeUnitAt(i);
          if (_isAllowedAlnum(u)) {
            prevWasPunct = false;
          } else if (!prevWasPunct && practicalPunct.codeUnits.contains(u)) {
            prevWasPunct = true;
          } else {
            return false;
          }
        }
      }
    }
    return true;
  }

  bool _isValidDomain(String domain) {
    if (domain.length < _minDomainLength || domain.length > maxDomainLength) {
      return false;
    }
    final labels = domain.split('.');
    if (!allowSingleLabelDomain && labels.length < 2) {
      return false;
    }
    if (labels.length == 1) {
      return _isValidHostLabel(labels.first) &&
          labels.first.codeUnits.any(_isAllowedLetter);
    }
    for (var i = 0; i < labels.length - 1; i++) {
      if (!_isValidHostLabel(labels[i])) {
        return false;
      }
    }
    final tld = labels.last;
    return tld.length >= 2 &&
        tld.length <= maxDomainLabelLength &&
        tld.codeUnits.every(_isAllowedLetter);
  }

  bool _isValidHostLabel(String label) =>
      label.isNotEmpty &&
      label.length <= maxDomainLabelLength &&
      _isAllowedAlnum(label.codeUnitAt(0)) &&
      _isAllowedAlnum(label.codeUnitAt(label.length - 1)) &&
      label.codeUnits.every((u) => _isAllowedAlnum(u) || u == 0x2D);

  static List<int> _partitionBudget(
    Random? rand,
    int budget,
    int count, {
    int minPart = 1,
    int maxPart = maxLocalPartLength,
  }) {
    final lengths = List<int>.filled(count, minPart);
    var rem = budget;
    for (var i = 0; i < count; i++) {
      final left = count - 1 - i;
      if (left == 0) {
        lengths[i] = rem;
      } else {
        final low = max(minPart, rem - left * maxPart);
        final high = min(maxPart, rem - left * minPart);
        final len = rand == null ? high : low + rand.nextInt(high - low + 1);
        lengths[i] = len;
        rem -= len;
      }
    }
    return lengths;
  }

  String _generateLocalPart(Random rand, int targetLength) {
    final maxAtoms = min(4, (targetLength + 1) ~/ 2);
    final atomCount = maxAtoms == 1 || rand.nextBool()
        ? 1
        : 2 + rand.nextInt(maxAtoms - 1);
    final lengths = _partitionBudget(
      rand,
      targetLength - (atomCount - 1),
      atomCount,
    );

    if (includeRfcSpecials) {
      final charset = '$_alphanumericPool$_rfcSpecialPool';
      return [
        for (final len in lengths) generateFromCharset(rand, charset, len),
      ].join('.');
    }

    final punct = _practicalLocalPunctuation;
    final forcePlus =
        allowSubAddressing && lengths.last >= 3 && rand.nextInt(100) < 30;
    return [
      for (var a = 0; a < atomCount; a++)
        _generatePracticalAtom(
          rand,
          lengths[a],
          punct: punct,
          forcePlus: forcePlus && a == atomCount - 1,
        ),
    ].join('.');
  }

  String _generatePracticalAtom(
    Random rand,
    int length, {
    required String punct,
    required bool forcePlus,
  }) {
    final base = generateFromCharset(rand, _alphanumericPool, length);
    if (length < 3) {
      return base;
    }
    final units = base.codeUnits.toList(growable: false);
    // Placing punctuation exclusively at odd interior indices guarantees
    // alphanumeric boundaries and non-adjacent punctuation.
    final plusIdx = forcePlus ? 1 + 2 * rand.nextInt((length - 1) ~/ 2) : -1;
    for (var i = 1; i < length - 1; i += 2) {
      if (i == plusIdx) {
        units[i] = 0x2B; // '+'
      } else if (rand.nextInt(100) < 20) {
        units[i] = punct.codeUnitAt(rand.nextInt(punct.length));
      }
    }
    return String.fromCharCodes(units);
  }

  String _generateDomain(Random rand, int targetLength) {
    if (allowSingleLabelDomain &&
        targetLength <= maxDomainLabelLength &&
        (targetLength < 4 || rand.nextInt(10) == 0)) {
      return _generateHostLabel(rand, targetLength, requireLetter: true);
    }

    final minLabels = max(2, (targetLength + 64) ~/ 64);
    final maxLabels = max(minLabels, min(5, targetLength ~/ 2));
    final labelCount = minLabels == maxLabels || rand.nextInt(100) < 55
        ? minLabels
        : minLabels + rand.nextInt(maxLabels - minLabels + 1);

    final charBudget = targetLength - (labelCount - 1);
    final nonTldCount = labelCount - 1;
    final tldLow = max(2, charBudget - nonTldCount * maxDomainLabelLength);
    final tldHigh = min(maxDomainLabelLength, charBudget - nonTldCount);
    final tldCap = tldLow <= 8 && rand.nextInt(100) < 80
        ? min(8, tldHigh)
        : tldHigh;
    final tldLen = pickBiasedLength(rand, tldLow, tldCap);

    final hostLengths = _partitionBudget(
      rand,
      charBudget - tldLen,
      nonTldCount,
      maxPart: maxDomainLabelLength,
    );
    return [
      for (final len in hostLengths)
        _generateHostLabel(rand, len, requireLetter: false),
      generateFromCharset(rand, _letterPool, tldLen),
    ].join('.');
  }

  String _generateHostLabel(
    Random rand,
    int length, {
    required bool requireLetter,
  }) {
    final firstPool = requireLetter ? _letterPool : _alphanumericPool;
    if (length == 1) {
      return generateFromCharset(rand, firstPool, 1);
    }
    final middle = length > 2
        ? generateFromCharset(rand, '$_alphanumericPool-', length - 2)
        : '';
    return '${generateFromCharset(rand, firstPool, 1)}'
        '$middle'
        '${generateFromCharset(rand, _alphanumericPool, 1)}';
  }

  String _minimalDomainOfLength(int targetLength) {
    if (allowSingleLabelDomain && targetLength < 4) {
      return 'a' * targetLength;
    }
    final labelCount = max(2, (targetLength + 64) ~/ 64);
    final charBudget = targetLength - (labelCount - 1);
    final nonTldCount = labelCount - 1;
    final tldLen = max(2, charBudget - nonTldCount * maxDomainLabelLength);
    final hostLengths = _partitionBudget(
      null,
      charBudget - tldLen,
      nonTldCount,
      maxPart: maxDomainLabelLength,
    );
    return [...hostLengths.map((len) => 'a' * len), 'a' * tldLen].join('.');
  }

  @override
  Iterable<Shrinkable<String>> get edgeCases sync* {
    _validateBounds();
    final maxLocal = min(maxLocalPartLength, maxLength - 1 - _minDomainLength);
    final maxDom = min(maxDomainLength, maxLength - 2);

    final candidates = [
      if (allowSingleLabelDomain) 'a@a',
      'a@a.aa',
      if (allowSubAddressing)
        'j.doe+sales@example.com'
      else
        'j.doe@example.com',
      if (allowUppercase) 'Jane.Doe@Example.COM',
      if (allowUppercase) 'A@A.AA',
      'user_1-2@sub-1.my-domain.co',
      if (includeRfcSpecials) '$_rfcSpecialPool@example.com',
      '${'a' * maxLocalPartLength}@a.aa',
      'a@${'a' * maxDomainLabelLength}.aa',
      '${'a' * maxLocal}@${_minimalDomainOfLength(maxLength - 1 - maxLocal)}',
      if (maxDom >= _minDomainLength) 'a@${_minimalDomainOfLength(maxDom)}',
    ];

    final seen = <String>{};
    for (final candidate in candidates) {
      if (_isValid(candidate) && seen.add(candidate)) {
        yield Shrinkable.fromValue(candidate, shrink);
      }
    }
  }

  @override
  String generate(Random rand) {
    _validateBounds();
    final maxLocal = min(maxLocalPartLength, maxLength - 1 - _minDomainLength);
    final localLen = pickBiasedLength(rand, 1, maxLocal);
    final maxDom = min(maxDomainLength, maxLength - 1 - localLen);
    final domainLen = rand.nextInt(100) < 8
        ? maxDom
        : pickBiasedLength(rand, _minDomainLength, maxDom);

    return '${_generateLocalPart(rand, localLen)}@'
        '${_generateDomain(rand, domainLen)}';
  }

  @override
  Iterable<String> shrink(String value) sync* {
    if (!_isValid(value)) {
      return;
    }
    final minimalDomain = allowSingleLabelDomain ? 'a' : 'a.aa';
    final minimalEmail = 'a@$minimalDomain';
    if (value == minimalEmail) {
      return;
    }

    final seen = <String>{value};
    bool canYield(String candidate) =>
        candidate.length <= value.length &&
        _isValid(candidate) &&
        seen.add(candidate);

    final at = value.indexOf('@');
    final local = value.substring(0, at);
    final domain = value.substring(at + 1);
    final atoms = local.split('.');
    final labels = domain.split('.');

    for (final quick in [
      minimalEmail,
      'a@$domain',
      '$local@$minimalDomain',
      '${atoms.map((a) => 'a' * a.length).join('.')}@$domain',
      '$local@${labels.map((l) => 'a' * l.length).join('.')}',
    ]) {
      if (canYield(quick)) {
        yield quick;
      }
    }

    final atomCharset =
        '$_alphanumericPool'
        '${includeRfcSpecials ? _rfcSpecialPool : _practicalLocalPunctuation}';
    final atomListStrategy = ListStrategy<String>(
      StringStrategy(
        minLength: 1,
        maxLength: maxLocalPartLength,
        charset: atomCharset,
      ),
      minLength: 1,
      maxLength: atoms.length,
    );
    for (final shrunkAtoms in atomListStrategy.shrink(atoms)) {
      final candidate = '${shrunkAtoms.join('.')}@$domain';
      if (canYield(candidate)) {
        yield candidate;
      }
    }

    final rawLabelStrategy = StringStrategy(
      minLength: 1,
      maxLength: maxDomainLabelLength,
      charset: '$_alphanumericPool-',
    );
    if (labels.length == 1) {
      for (final shrunk in rawLabelStrategy.shrink(labels.first)) {
        final candidate = '$local@$shrunk';
        if (canYield(candidate)) {
          yield candidate;
        }
      }
      return;
    }

    final hostLabels = labels.sublist(0, labels.length - 1);
    final tld = labels.last;
    if (allowSingleLabelDomain && canYield('$local@${hostLabels.first}')) {
      yield '$local@${hostLabels.first}';
    }

    final hostListStrategy = ListStrategy<String>(
      rawLabelStrategy,
      minLength: 1,
      maxLength: hostLabels.length,
    );
    for (final shrunkHosts in hostListStrategy.shrink(hostLabels)) {
      final candidate = '$local@${shrunkHosts.join('.')}.$tld';
      if (canYield(candidate)) {
        yield candidate;
      }
    }

    final tldStrategy = StringStrategy(
      minLength: 2,
      maxLength: maxDomainLabelLength,
      charset: _letterPool,
    );
    for (final shrunkTld in tldStrategy.shrink(tld)) {
      final candidate = '$local@${hostLabels.join('.')}.$shrunkTld';
      if (canYield(candidate)) {
        yield candidate;
      }
    }
  }

  @override
  String describeValue(String value) =>
      const StringStrategy().describeValue(value);
}

/// Returns a strategy that generates RFC-compliant email addresses.
///
/// Throws an [ArgumentError] if [maxLength] exceeds
/// [EmailStrategy.maxTotalLength] or is smaller than the shortest valid email
/// (`3` when [allowSingleLabelDomain] is `true`, `6` otherwise).
TestStrategy<String> emailStrategy({
  int maxLength = EmailStrategy.maxTotalLength,
  bool allowSubAddressing = true,
  bool allowUppercase = true,
  bool includeRfcSpecials = false,
  bool allowSingleLabelDomain = false,
}) {
  final minLength = allowSingleLabelDomain ? 3 : 6;
  if (maxLength > EmailStrategy.maxTotalLength || maxLength < minLength) {
    throw ArgumentError.value(
      maxLength,
      'maxLength',
      'must be in [$minLength, ${EmailStrategy.maxTotalLength}]',
    );
  }
  return EmailStrategy(
    maxLength: maxLength,
    allowSubAddressing: allowSubAddressing,
    allowUppercase: allowUppercase,
    includeRfcSpecials: includeRfcSpecials,
    allowSingleLabelDomain: allowSingleLabelDomain,
  );
}
