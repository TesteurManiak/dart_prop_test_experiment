import 'dart:math' show Random, max, min;

import 'collection_utils.dart' show pickBiasedLength;
import 'list_strategy.dart' show ListStrategy;
import 'string_strategy.dart' show StringStrategy, generateFromCharset;

/// The maximum DNS (RFC 1035) length of a single domain label.
const int maxDomainLabelLength = 63;

/// The maximum ASCII text length of a domain name (255 DNS wire octets).
const int maxDomainLength = 253;

/// Returns the ASCII letter pool used in domain names for [allowUppercase].
String domainLetterPool({required bool allowUppercase}) => allowUppercase
    ? '${StringStrategy.asciiLowercase}${StringStrategy.asciiUppercase}'
    : StringStrategy.asciiLowercase;

/// Returns the ASCII alphanumeric pool used in domain labels for
/// [allowUppercase].
String domainAlphanumericPool({required bool allowUppercase}) => allowUppercase
    ? StringStrategy.alphanumericChars
    : '${StringStrategy.asciiLowercase}${StringStrategy.digits}';

/// Returns whether [codeUnit] is an allowed ASCII letter for [allowUppercase].
bool isAllowedAsciiLetter(int codeUnit, {required bool allowUppercase}) =>
    (codeUnit >= 0x61 && codeUnit <= 0x7A) ||
    (allowUppercase && codeUnit >= 0x41 && codeUnit <= 0x5A);

/// Returns whether [codeUnit] is an allowed ASCII alphanumeric character for
/// [allowUppercase].
bool isAllowedAsciiAlnum(int codeUnit, {required bool allowUppercase}) =>
    isAllowedAsciiLetter(codeUnit, allowUppercase: allowUppercase) ||
    (codeUnit >= 0x30 && codeUnit <= 0x39);

/// Partitions [budget] across [count] segments bounded by `[minPart, maxPart]`.
///
/// When [rand] is `null`, greedily maximizes earlier segments; otherwise samples
/// each segment length uniformly within the feasible sub-range.
List<int> partitionBudget(
  Random? rand,
  int budget,
  int count, {
  int minPart = 1,
  int maxPart = 64,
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

bool _isValidHostLabel(String label, {required bool allowUppercase}) =>
    label.isNotEmpty &&
    label.length <= maxDomainLabelLength &&
    isAllowedAsciiAlnum(label.codeUnitAt(0), allowUppercase: allowUppercase) &&
    isAllowedAsciiAlnum(
      label.codeUnitAt(label.length - 1),
      allowUppercase: allowUppercase,
    ) &&
    label.codeUnits.every(
      (u) =>
          isAllowedAsciiAlnum(u, allowUppercase: allowUppercase) || u == 0x2D,
    );

/// Returns whether [domain] satisfies RFC 1035 / RFC 1123 hostname rules under
/// [allowUppercase] and [allowSingleLabelDomain].
bool isValidDomain(
  String domain, {
  required bool allowUppercase,
  required bool allowSingleLabelDomain,
}) {
  final minLen = allowSingleLabelDomain ? 1 : 4;
  if (domain.length < minLen || domain.length > maxDomainLength) {
    return false;
  }
  final labels = domain.split('.');
  if (!allowSingleLabelDomain && labels.length < 2) {
    return false;
  }
  if (labels.length == 1) {
    return _isValidHostLabel(labels.first, allowUppercase: allowUppercase) &&
        labels.first.codeUnits.any(
          (u) => isAllowedAsciiLetter(u, allowUppercase: allowUppercase),
        );
  }
  for (var i = 0; i < labels.length - 1; i++) {
    if (!_isValidHostLabel(labels[i], allowUppercase: allowUppercase)) {
      return false;
    }
  }
  final tld = labels.last;
  return tld.length >= 2 &&
      tld.length <= maxDomainLabelLength &&
      tld.codeUnits.every(
        (u) => isAllowedAsciiLetter(u, allowUppercase: allowUppercase),
      );
}

String _generateHostLabel(
  Random rand,
  int length, {
  required String letterPool,
  required String alnumPool,
  required bool requireLetter,
}) {
  final firstPool = requireLetter ? letterPool : alnumPool;
  if (length == 1) {
    return generateFromCharset(rand, firstPool, 1);
  }
  final middle = length > 2
      ? generateFromCharset(rand, '$alnumPool-', length - 2)
      : '';
  return '${generateFromCharset(rand, firstPool, 1)}'
      '$middle'
      '${generateFromCharset(rand, alnumPool, 1)}';
}

/// Generates a valid RFC 1035 / RFC 1123 domain name of exact [targetLength].
String generateDomain(
  Random rand,
  int targetLength, {
  required bool allowUppercase,
  required bool allowSingleLabelDomain,
}) {
  final letterPool = domainLetterPool(allowUppercase: allowUppercase);
  final alnumPool = domainAlphanumericPool(allowUppercase: allowUppercase);

  if (allowSingleLabelDomain &&
      targetLength <= maxDomainLabelLength &&
      (targetLength < 4 || rand.nextInt(10) == 0)) {
    return _generateHostLabel(
      rand,
      targetLength,
      letterPool: letterPool,
      alnumPool: alnumPool,
      requireLetter: true,
    );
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

  final hostLengths = partitionBudget(
    rand,
    charBudget - tldLen,
    nonTldCount,
    maxPart: maxDomainLabelLength,
  );
  return [
    for (final len in hostLengths)
      _generateHostLabel(
        rand,
        len,
        letterPool: letterPool,
        alnumPool: alnumPool,
        requireLetter: false,
      ),
    generateFromCharset(rand, letterPool, tldLen),
  ].join('.');
}

/// Returns a deterministic minimal domain consisting only of `'a'` labels with
/// exact [targetLength].
String minimalDomainOfLength(
  int targetLength, {
  required bool allowSingleLabelDomain,
}) {
  if (allowSingleLabelDomain && targetLength < 4) {
    return 'a' * targetLength;
  }
  final labelCount = max(2, (targetLength + 64) ~/ 64);
  final charBudget = targetLength - (labelCount - 1);
  final nonTldCount = labelCount - 1;
  final tldLen = max(2, charBudget - nonTldCount * maxDomainLabelLength);
  final hostLengths = partitionBudget(
    null,
    charBudget - tldLen,
    nonTldCount,
    maxPart: maxDomainLabelLength,
  );
  return [...hostLengths.map((len) => 'a' * len), 'a' * tldLen].join('.');
}

/// Yields strictly simpler valid domains for [domain] toward `'a'` or `'a.aa'`.
Iterable<String> shrinkDomain(
  String domain, {
  required bool allowUppercase,
  required bool allowSingleLabelDomain,
}) sync* {
  if (!isValidDomain(
    domain,
    allowUppercase: allowUppercase,
    allowSingleLabelDomain: allowSingleLabelDomain,
  )) {
    return;
  }

  final minimalDomain = allowSingleLabelDomain ? 'a' : 'a.aa';
  if (domain == minimalDomain) {
    return;
  }

  final seen = <String>{domain};
  bool canYield(String candidate) =>
      candidate.length <= domain.length &&
      isValidDomain(
        candidate,
        allowUppercase: allowUppercase,
        allowSingleLabelDomain: allowSingleLabelDomain,
      ) &&
      seen.add(candidate);

  final labels = domain.split('.');
  for (final quick in [
    minimalDomain,
    labels.map((l) => 'a' * l.length).join('.'),
  ]) {
    if (canYield(quick)) {
      yield quick;
    }
  }

  final letterPool = domainLetterPool(allowUppercase: allowUppercase);
  final alnumPool = domainAlphanumericPool(allowUppercase: allowUppercase);
  final rawLabelStrategy = StringStrategy(
    minLength: 1,
    maxLength: maxDomainLabelLength,
    charset: '$alnumPool-',
  );

  if (labels.length == 1) {
    for (final shrunk in rawLabelStrategy.shrink(labels.first)) {
      if (canYield(shrunk)) {
        yield shrunk;
      }
    }
    return;
  }

  final hostLabels = labels.sublist(0, labels.length - 1);
  final tld = labels.last;
  if (allowSingleLabelDomain && canYield(hostLabels.first)) {
    yield hostLabels.first;
  }

  final hostListStrategy = ListStrategy<String>(
    rawLabelStrategy,
    minLength: 1,
    maxLength: hostLabels.length,
  );
  for (final shrunkHosts in hostListStrategy.shrink(hostLabels)) {
    final candidate = '${shrunkHosts.join('.')}.$tld';
    if (canYield(candidate)) {
      yield candidate;
    }
  }

  final tldStrategy = StringStrategy(
    minLength: 2,
    maxLength: maxDomainLabelLength,
    charset: letterPool,
  );
  for (final shrunkTld in tldStrategy.shrink(tld)) {
    final candidate = '${hostLabels.join('.')}.$shrunkTld';
    if (canYield(candidate)) {
      yield candidate;
    }
  }
}
