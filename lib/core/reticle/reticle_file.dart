// Reader for the `.reticle` XML format of the Gehtsoft BallisticCalculator
// library, and its conversion to the SVG convention this app's reticle view
// expects (origin at the aiming point, one unit = one milliradian, y down).
//
// Pure Dart on purpose: no Flutter and no XML package, so it can be unit
// tested on its own and adds no dependency. The format is attribute-only
// XML, which the small tag scanner below covers.

import 'dart:math' as math;

class ReticleFormatException implements Exception {
  ReticleFormatException(this.message);

  final String message;

  @override
  String toString() => 'ReticleFormatException: $message';
}

/// A hold point of a reticle (a `<bdc>` anchor), in the app's SVG space:
/// milliradians, x right, y **down**.
class ReticleHoldPoint {
  const ReticleHoldPoint({
    required this.xMrad,
    required this.yMrad,
    required this.textOffsetMrad,
    required this.textHeightMrad,
  });

  final double xMrad;
  final double yMrad;
  final double textOffsetMrad;
  final double textHeightMrad;
}

/// Converts an angular measurement such as `0.25moa` or `-4mrad` to
/// milliradians. Throws [ReticleFormatException] when it cannot be read.
double parseAngleMrad(String text) {
  final t = text.trim();
  // Longest names first so that `mrad` is not read as `rad`.
  const units = <String, double Function(double)>{
    'in/100yd': _inPer100Yd,
    'cm/100m': _cmPer100M,
    'percent': _percent,
    'arcsec': _arcsec,
    'mrad': _mrad,
    'turn': _turn,
    'moa': _moa,
    'mil': _natoMil,
    'rad': _rad,
    'deg': _deg,
    'ths': _ths,
    'gon': _gon,
    '°': _deg,
    'ᵍ': _gon,
    '%': _percent,
  };
  for (final e in units.entries) {
    if (t.endsWith(e.key)) {
      final number = double.tryParse(
        t.substring(0, t.length - e.key.length).trim(),
      );
      if (number == null || number.isNaN || number.isInfinite) break;
      return e.value(number);
    }
  }
  throw ReticleFormatException('Cannot read the angle "$text"');
}

double _mrad(double v) => v;
double _rad(double v) => v * 1000;
double _moa(double v) => v * math.pi / 10.8;
double _deg(double v) => v * math.pi / 0.18;
double _natoMil(double v) => v * 2 * math.pi / 6.4;
double _ths(double v) => v * 2 * math.pi / 3.0;
double _arcsec(double v) => v * math.pi / 648.0;
double _turn(double v) => v * 2000 * math.pi;
double _gon(double v) => v * math.pi / 0.2;
double _cmPer100M(double v) => math.atan(v / 10000) * 1000;
double _inPer100Yd(double v) => math.atan(v / 3600) * 1000;
double _percent(double v) => math.atan(v / 100) * 1000;

class _Tag {
  _Tag(this.name, this.attrs, {required this.isClose, required this.selfClose});

  final String name;
  final Map<String, String> attrs;
  final bool isClose;
  final bool selfClose;
}

final _tagRe = RegExp(
  r"""<(/?)([A-Za-z][\w.\-]*)((?:\s+[\w:.\-]+\s*=\s*(?:"[^"]*"|'[^']*'))*)\s*(/?)>""",
);
final _attrRe = RegExp(
  r"""([\w:.\-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')""",
);

String _unescape(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');

String _escape(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

Iterable<_Tag> _scan(String xml) sync* {
  final cleaned = xml
      .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '')
      .replaceAll(RegExp(r'<\?.*?\?>', dotAll: true), '');
  for (final m in _tagRe.allMatches(cleaned)) {
    final attrs = <String, String>{};
    for (final a in _attrRe.allMatches(m.group(3) ?? '')) {
      attrs[a.group(1)!] = _unescape(a.group(2) ?? a.group(3) ?? '');
    }
    yield _Tag(
      m.group(2)!,
      attrs,
      isClose: m.group(1) == '/',
      selfClose: m.group(4) == '/',
    );
  }
}

/// Number formatting for SVG output: at most five decimals, no trailing zeros.
String _n(double v) {
  if (v == v.roundToDouble() && v.abs() < 1e9) return v.round().toString();
  var s = v.toStringAsFixed(5);
  s = s.replaceFirst(RegExp(r'0+$'), '');
  if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  return s == '-0' ? '0' : s;
}

/// A parsed `.reticle` file.
class ReticleFile {
  ReticleFile._({
    required this.name,
    required this.halfExtentMrad,
    required this.holdPoints,
    required String svgBody,
  }) : _svgBody = svgBody;

  /// The reticle's `name` attribute (may be empty).
  final String name;

  /// Half the side of the square, origin-centred view that contains the whole
  /// field of view declared by the file.
  final double halfExtentMrad;

  /// The `<bdc>` anchors, in document order.
  final List<ReticleHoldPoint> holdPoints;

  final String _svgBody;

  /// The reticle as an SVG in this app's convention. `black` becomes the
  /// theme's `onSurface` role and `white` its `surface` role, so imported
  /// reticles follow light and dark themes like the built-in ones.
  String toSvg() {
    final h = _n(halfExtentMrad);
    final side = _n(halfExtentMrad * 2);
    return '<svg xmlns="http://www.w3.org/2000/svg" '
        'viewBox="-$h -$h $side $side" '
        'shape-rendering="geometricPrecision">\n$_svgBody</svg>\n';
  }

  static ReticleFile parse(String xml) {
    final tags = _scan(xml).toList();
    if (tags.isEmpty || tags.first.name != 'reticle' || tags.first.isClose) {
      throw ReticleFormatException('Not a .reticle file: no <reticle> root');
    }
    final root = tags.first.attrs;

    double req(Map<String, String> a, String key, String element) {
      final v = a[key];
      if (v == null) {
        throw ReticleFormatException('<$element> has no "$key"');
      }
      return parseAngleMrad(v);
    }

    double? opt(Map<String, String> a, String key) {
      final v = a[key];
      return v == null ? null : parseAngleMrad(v);
    }

    final sizeX = req(root, 'size-x', 'reticle');
    final sizeY = req(root, 'size-y', 'reticle');
    if (sizeX <= 0 || sizeY <= 0) {
      throw ReticleFormatException('Reticle size must be positive');
    }
    final zeroX = opt(root, 'zero-x') ?? sizeX / 2;
    final zeroY = opt(root, 'zero-y') ?? sizeY / 2;
    final half = [
      zeroX,
      sizeX - zeroX,
      zeroY,
      sizeY - zeroY,
    ].reduce(math.max);
    if (half <= 0) {
      throw ReticleFormatException('Reticle zero is outside its field of view');
    }

    // The format's "thinnest renderable" line, for elements with no width.
    final hairline = half / 400;

    String color(String? c) {
      final v = (c ?? 'black').trim();
      if (v.isEmpty || v.toLowerCase() == 'black') return 'onSurface';
      if (v.toLowerCase() == 'white') return 'surface';
      // Anything else is passed through, limited to characters a CSS colour
      // can contain so that a file cannot inject markup.
      return RegExp(r'^[#\w(),.% ]+$').hasMatch(v) ? v : 'onSurface';
    }

    String dash(String? style, double width) => switch (style) {
      'Dashed' => ' stroke-dasharray="${_n(4 * width)} ${_n(3 * width)}"',
      'Dotted' =>
        ' stroke-dasharray="${_n(width)} ${_n(2 * width)}" '
            'stroke-linecap="round"',
      _ => '',
    };

    bool flag(Map<String, String> a, String key) => a[key] == 'true';

    final body = StringBuffer();
    final holds = <ReticleHoldPoint>[];
    final stack = <String>[];

    // State of the <reticle-path> being read, if any.
    Map<String, String>? pathAttrs;
    StringBuffer? pathData;

    void closePath() {
      final a = pathAttrs;
      final d = pathData;
      pathAttrs = null;
      pathData = null;
      if (a == null || d == null || d.isEmpty) return;
      final c = color(a['color']);
      if (flag(a, 'fill')) {
        body.writeln('  <path d="${d}Z" fill="$c" stroke="none"/>');
      } else {
        final w = opt(a, 'line-width') ?? hairline;
        body.writeln(
          '  <path d="${d.toString().trimRight()}" fill="none" stroke="$c" '
          'stroke-width="${_n(w)}"${dash(a['line-style'], w)}/>',
        );
      }
    }

    for (final tag in tags.skip(1)) {
      if (tag.isClose) {
        if (tag.name == 'reticle-path') closePath();
        if (stack.isNotEmpty && stack.last == tag.name) stack.removeLast();
        continue;
      }
      final a = tag.attrs;
      final parent = stack.isEmpty ? '' : stack.last;

      switch (tag.name) {
        case 'reticle-line':
          final w = opt(a, 'line-width') ?? hairline;
          body.writeln(
            '  <line x1="${_n(req(a, 'start-x', tag.name))}" '
            'y1="${_n(-req(a, 'start-y', tag.name))}" '
            'x2="${_n(req(a, 'end-x', tag.name))}" '
            'y2="${_n(-req(a, 'end-y', tag.name))}" '
            'stroke="${color(a['line-color'])}" '
            'stroke-width="${_n(w)}"${dash(a['line-style'], w)}/>',
          );
        case 'reticle-circle':
          final c = color(a['color']);
          final lw = opt(a, 'line-width');
          final head =
              '  <circle cx="${_n(req(a, 'center-x', tag.name))}" '
              'cy="${_n(-req(a, 'center-y', tag.name))}" '
              'r="${_n(req(a, 'radius', tag.name))}"';
          if (flag(a, 'fill')) {
            body.writeln(
              lw == null
                  ? '$head fill="$c" stroke="none"/>'
                  : '$head fill="$c" stroke="$c" stroke-width="${_n(lw)}"/>',
            );
          } else {
            final w = lw ?? hairline;
            body.writeln(
              '$head fill="none" stroke="$c" '
              'stroke-width="${_n(w)}"${dash(a['line-style'], w)}/>',
            );
          }
        case 'reticle-rectangle':
          final c = color(a['color']);
          final head =
              '  <rect x="${_n(req(a, 'position-x', tag.name))}" '
              'y="${_n(-req(a, 'position-y', tag.name))}" '
              'width="${_n(req(a, 'size-x', tag.name).abs())}" '
              'height="${_n(req(a, 'size-y', tag.name).abs())}"';
          if (flag(a, 'fill')) {
            body.writeln('$head fill="$c" stroke="none"/>');
          } else {
            final w = opt(a, 'line-width') ?? hairline;
            body.writeln(
              '$head fill="none" stroke="$c" '
              'stroke-width="${_n(w)}"${dash(a['line-style'], w)}/>',
            );
          }
        case 'reticle-text':
          final anchor = switch (a['anchor']) {
            'Right' => 'end',
            'Center' => 'middle',
            _ => 'start',
          };
          body.writeln(
            '  <text x="${_n(req(a, 'position-x', tag.name))}" '
            'y="${_n(-req(a, 'position-y', tag.name))}" '
            'font-size="${_n(req(a, 'text-height', tag.name))}" '
            'text-anchor="$anchor" fill="${color(a['text-color'])}">'
            '${_escape(a['text'] ?? '')}</text>',
          );
        case 'reticle-path':
          closePath();
          pathAttrs = a;
          pathData = StringBuffer();
          if (tag.selfClose) closePath();
        case 'reticle-path-move-to':
          pathData?.write(
            'M${_n(req(a, 'position-x', tag.name))} '
            '${_n(-req(a, 'position-y', tag.name))} ',
          );
        case 'reticle-path-line-to':
          pathData?.write(
            'L${_n(req(a, 'position-x', tag.name))} '
            '${_n(-req(a, 'position-y', tag.name))} ',
          );
        case 'reticle-path-arc':
          final r = _n(req(a, 'radius', tag.name));
          pathData?.write(
            'A$r $r 0 ${flag(a, 'major-arc') ? 1 : 0} '
            '${flag(a, 'clockwise') ? 1 : 0} '
            '${_n(req(a, 'position-x', tag.name))} '
            '${_n(-req(a, 'position-y', tag.name))} ',
          );
        case 'bdc':
          // The collection wrapper and its items share the tag name; only
          // the items carry a position.
          if (parent == 'bdc' && a.containsKey('position-y')) {
            holds.add(
              ReticleHoldPoint(
                xMrad: opt(a, 'position-x') ?? 0,
                yMrad: -req(a, 'position-y', tag.name),
                textOffsetMrad: opt(a, 'text-offset') ?? 0,
                textHeightMrad: opt(a, 'text-height') ?? half / 30,
              ),
            );
          }
      }
      if (!tag.selfClose) stack.add(tag.name);
    }
    closePath();

    if (body.isEmpty) {
      throw ReticleFormatException('The reticle has nothing to draw');
    }

    return ReticleFile._(
      name: (root['name'] ?? '').trim(),
      halfExtentMrad: half,
      holdPoints: List.unmodifiable(holds),
      svgBody: body.toString(),
    );
  }
}
