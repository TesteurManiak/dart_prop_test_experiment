import 'dart:math' show Random;

import 'collection_utils.dart' show pickBiasedLength;
import 'domain_utils.dart'
    show generateDomain, isValidDomain, maxDomainLabelLength, shrinkDomain;
import 'int_strategy.dart' show IntStrategy;
import 'list_strategy.dart' show ListStrategy;
import 'map_strategy.dart' show MapStrategy;
import 'shrinkable.dart';
import 'strategy.dart';
import 'string_strategy.dart' show StringStrategy;
import 'tuple_strategy.dart' show elementOf;

/// A [TestStrategy] that generates RFC 3986 [Uri] values with valid schemes,
/// DNS hostnames, optional ports, path segments, query parameters, and
/// fragments.
///
/// Shrinking simplifies optional components (`port`, `path`, `query`, `fragment`)
/// toward `null` or empty, simplifies the host toward `'a.aa'`, and shrinks the
/// scheme toward the first element of [schemes].
class const UriStrategy({
  /// Allowed URI schemes (non-empty; each matching RFC 3986 syntax).
  final List<String> schemes = const ['http', 'https'],

  /// Whether generated URIs may include an explicit non-default port.
  final bool allowPort = true,

  /// Whether generated URIs may include path segments.
  final bool allowPath = true,

  /// Whether generated URIs may include query parameters.
  final bool allowQuery = true,

  /// Whether generated URIs may include a fragment identifier.
  final bool allowFragment = true,
}) extends TestStrategy<Uri> {
  this : assert(schemes.length > 0, 'schemes must not be empty');

  static final RegExp _schemeRegex = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*$');
  static const String _unreservedChars =
      '${StringStrategy.alphanumericChars}-._~';
  static const String _queryChars = _unreservedChars;

  static final TestStrategy<String> _pathSegmentStrategy = const StringStrategy(
    minLength: 1,
    maxLength: 16,
    charset: _unreservedChars,
  ).where((segment) => segment != '.' && segment != '..');

  static final ListStrategy<String> _pathStrategy = ListStrategy<String>(
    _pathSegmentStrategy,
    minLength: 0,
    maxLength: 4,
  );

  static const MapStrategy<String, String> _queryStrategy =
      MapStrategy<String, String>(
        StringStrategy(minLength: 1, maxLength: 12, charset: _queryChars),
        StringStrategy(minLength: 0, maxLength: 16, charset: _queryChars),
        minLength: 0,
        maxLength: 3,
      );

  static const StringStrategy _fragmentValueStrategy = StringStrategy(
    minLength: 1,
    maxLength: 16,
    charset: _unreservedChars,
  );

  List<String> _validateAndNormalizeSchemes() {
    if (schemes.isEmpty) {
      throw ArgumentError.value(schemes, 'schemes', 'must not be empty');
    }
    final normalized = <String>[];
    for (final scheme in schemes) {
      if (!_schemeRegex.hasMatch(scheme)) {
        throw ArgumentError.value(
          scheme,
          'schemes',
          'contains invalid RFC 3986 scheme',
        );
      }
      normalized.add(scheme.toLowerCase());
    }
    return normalized;
  }

  static int? _defaultPortForScheme(String scheme) => switch (scheme) {
    'http' || 'ws' => 80,
    'https' || 'wss' => 443,
    _ => null,
  };

  static TestStrategy<int?> _portStrategyForScheme(String scheme) {
    final defaultPort = _defaultPortForScheme(scheme);
    final base = const IntStrategy(
      min: 1,
      max: 65535,
    ).nullable(nullProbability: 0.75);
    if (defaultPort == null) {
      return base;
    }
    return base.where((port) => port == null || port != defaultPort);
  }

  static Shrinkable<String> _hostNode(String host) =>
      Shrinkable<String>.fromValue(
        host,
        (h) => shrinkDomain(
          h,
          allowUppercase: false,
          allowSingleLabelDomain: false,
        ),
      );

  static Uri _composeUri({
    required String scheme,
    required String host,
    required int? port,
    required List<String> pathSegments,
    required Map<String, String> queryParameters,
    required String? fragment,
  }) => Uri(
    scheme: scheme,
    host: host,
    port: port != null && port == _defaultPortForScheme(scheme) ? null : port,
    pathSegments: pathSegments,
    queryParameters: queryParameters.isEmpty ? null : queryParameters,
    fragment: fragment,
  );

  Shrinkable<Uri> _buildTree({
    required Shrinkable<String> schemeNode,
    required Shrinkable<String> hostNode,
    required Shrinkable<int?> portNode,
    required Shrinkable<List<String>> pathNode,
    required Shrinkable<Map<String, String>> queryNode,
    required Shrinkable<String?> fragmentNode,
  }) {
    final current = _composeUri(
      scheme: schemeNode.value,
      host: hostNode.value,
      port: portNode.value,
      pathSegments: pathNode.value,
      queryParameters: queryNode.value,
      fragment: fragmentNode.value,
    );

    return Shrinkable<Uri>(current, () sync* {
      final seen = <Uri>{current};
      Shrinkable<Uri>? tryWrap(
        Shrinkable<String> s,
        Shrinkable<String> h,
        Shrinkable<int?> p,
        Shrinkable<List<String>> path,
        Shrinkable<Map<String, String>> q,
        Shrinkable<String?> frag,
      ) {
        final wrapped = _buildTree(
          schemeNode: s,
          hostNode: h,
          portNode: p,
          pathNode: path,
          queryNode: q,
          fragmentNode: frag,
        );
        return seen.add(wrapped.value) ? wrapped : null;
      }

      for (final nextPort in portNode.shrinks) {
        final node = tryWrap(
          schemeNode,
          hostNode,
          nextPort,
          pathNode,
          queryNode,
          fragmentNode,
        );
        if (node != null) yield node;
      }
      for (final nextPath in pathNode.shrinks) {
        final node = tryWrap(
          schemeNode,
          hostNode,
          portNode,
          nextPath,
          queryNode,
          fragmentNode,
        );
        if (node != null) yield node;
      }
      for (final nextQuery in queryNode.shrinks) {
        final node = tryWrap(
          schemeNode,
          hostNode,
          portNode,
          pathNode,
          nextQuery,
          fragmentNode,
        );
        if (node != null) yield node;
      }
      for (final nextFragment in fragmentNode.shrinks) {
        final node = tryWrap(
          schemeNode,
          hostNode,
          portNode,
          pathNode,
          queryNode,
          nextFragment,
        );
        if (node != null) yield node;
      }
      for (final nextHost in hostNode.shrinks) {
        final node = tryWrap(
          schemeNode,
          nextHost,
          portNode,
          pathNode,
          queryNode,
          fragmentNode,
        );
        if (node != null) yield node;
      }
      for (final nextScheme in schemeNode.shrinks) {
        final node = tryWrap(
          nextScheme,
          hostNode,
          portNode,
          pathNode,
          queryNode,
          fragmentNode,
        );
        if (node != null) yield node;
      }
    });
  }

  Shrinkable<Uri> _treeFromUri(Uri uri, List<String> normalizedSchemes) {
    final schemeStrat = elementOf(normalizedSchemes);
    final portStrat = _portStrategyForScheme(uri.scheme);
    final fragmentStrat = _fragmentValueStrategy.nullable(
      nullProbability: 0.75,
    );

    return _buildTree(
      schemeNode: Shrinkable<String>.fromValue(uri.scheme, schemeStrat.shrink),
      hostNode: _hostNode(uri.host),
      portNode: allowPort
          ? Shrinkable<int?>.fromValue(
              uri.hasPort ? uri.port : null,
              portStrat.shrink,
            )
          : Shrinkable<int?>(null),
      pathNode: allowPath
          ? Shrinkable<List<String>>.fromValue(
              uri.pathSegments,
              _pathStrategy.shrink,
            )
          : Shrinkable<List<String>>(const []),
      queryNode: allowQuery
          ? Shrinkable<Map<String, String>>.fromValue(
              uri.queryParameters,
              _queryStrategy.shrink,
            )
          : Shrinkable<Map<String, String>>(const {}),
      fragmentNode: allowFragment
          ? Shrinkable<String?>.fromValue(
              uri.hasFragment ? uri.fragment : null,
              fragmentStrat.shrink,
            )
          : Shrinkable<String?>(null),
    );
  }

  bool _isValidUri(Uri value, List<String> normalizedSchemes) {
    if (!value.hasScheme || !normalizedSchemes.contains(value.scheme)) {
      return false;
    }
    if (value.userInfo.isNotEmpty) {
      return false;
    }
    if (!isValidDomain(
      value.host,
      allowUppercase: false,
      allowSingleLabelDomain: false,
    )) {
      return false;
    }
    if (!allowPort && value.hasPort) {
      return false;
    }
    if (!allowPath && value.path.isNotEmpty) {
      return false;
    }
    if (!allowQuery && value.hasQuery) {
      return false;
    }
    if (!allowFragment && value.hasFragment) {
      return false;
    }
    return true;
  }

  @override
  Iterable<Shrinkable<Uri>> get edgeCases sync* {
    final normalizedSchemes = _validateAndNormalizeSchemes();
    final firstScheme = normalizedSchemes.first;
    final candidates = <Uri>[
      Uri.parse('$firstScheme://a.aa'),
      if (normalizedSchemes.length > 1)
        Uri.parse('${normalizedSchemes.last}://a.aa'),
      _composeUri(
        scheme: firstScheme,
        host: 'sub.example.com',
        port: allowPort ? 8080 : null,
        pathSegments: allowPath ? const ['users', 'profile'] : const [],
        queryParameters: allowQuery
            ? const {'q': 'test', 'page': '1'}
            : const {},
        fragment: allowFragment ? 'section' : null,
      ),
      if (allowPath)
        _composeUri(
          scheme: firstScheme,
          host: 'my-host.example.co',
          port: null,
          pathSegments: const ['a', 'b', 'c'],
          queryParameters: const {},
          fragment: null,
        ),
      if (allowPort)
        _composeUri(
          scheme: firstScheme,
          host: 'a.aa',
          port: 65535,
          pathSegments: const [],
          queryParameters: const {},
          fragment: null,
        ),
    ];

    final seen = <Uri>{};
    for (final candidate in candidates) {
      if (seen.add(candidate)) {
        yield _treeFromUri(candidate, normalizedSchemes);
      }
    }
  }

  @override
  Uri generate(Random rand) => generateShrinkable(rand).value;

  @override
  Shrinkable<Uri> generateShrinkable(Random rand) {
    final normalizedSchemes = _validateAndNormalizeSchemes();
    final schemeNode = elementOf(normalizedSchemes).generateShrinkable(rand);

    final hostLength = pickBiasedLength(rand, 4, maxDomainLabelLength);
    final host = generateDomain(
      rand,
      hostLength,
      allowUppercase: false,
      allowSingleLabelDomain: false,
    );
    final hostNode = _hostNode(host);

    final portNode = allowPort
        ? _portStrategyForScheme(schemeNode.value).generateShrinkable(rand)
        : Shrinkable<int?>(null);

    final pathNode = allowPath
        ? _pathStrategy.generateShrinkable(rand)
        : Shrinkable<List<String>>(const []);

    final queryNode = allowQuery
        ? _queryStrategy.generateShrinkable(rand)
        : Shrinkable<Map<String, String>>(const {});

    final fragmentNode = allowFragment
        ? _fragmentValueStrategy
              .nullable(nullProbability: 0.75)
              .generateShrinkable(rand)
        : Shrinkable<String?>(null);

    return _buildTree(
      schemeNode: schemeNode,
      hostNode: hostNode,
      portNode: portNode,
      pathNode: pathNode,
      queryNode: queryNode,
      fragmentNode: fragmentNode,
    );
  }

  @override
  Iterable<Uri> shrink(Uri value) {
    final normalizedSchemes = _validateAndNormalizeSchemes();
    if (!_isValidUri(value, normalizedSchemes)) {
      return const [];
    }
    return _treeFromUri(
      value,
      normalizedSchemes,
    ).shrinks.map((node) => node.value);
  }
}

/// Returns a strategy generating RFC 3986 [Uri] values.
///
/// Throws an [ArgumentError] if [schemes] is empty or contains any scheme that
/// does not match RFC 3986 syntax (`^[a-zA-Z][a-zA-Z0-9+.-]*$`).
TestStrategy<Uri> uriStrategy({
  List<String> schemes = const ['http', 'https'],
  bool allowPort = true,
  bool allowPath = true,
  bool allowQuery = true,
  bool allowFragment = true,
}) {
  if (schemes.isEmpty) {
    throw ArgumentError.value(schemes, 'schemes', 'must not be empty');
  }
  final normalized = <String>[];
  for (final scheme in schemes) {
    if (!UriStrategy._schemeRegex.hasMatch(scheme)) {
      throw ArgumentError.value(
        scheme,
        'schemes',
        'contains invalid RFC 3986 scheme',
      );
    }
    normalized.add(scheme.toLowerCase());
  }

  return UriStrategy(
    schemes: List<String>.unmodifiable(normalized),
    allowPort: allowPort,
    allowPath: allowPath,
    allowQuery: allowQuery,
    allowFragment: allowFragment,
  );
}
