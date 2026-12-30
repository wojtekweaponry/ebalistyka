// Unit tests for the .reticle reader and its SVG conversion. Pure Dart.

import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:ebalistyka/core/reticle/reticle_file.dart';
import 'package:ebalistyka/core/reticle/user_reticles.dart';

const _milDot = '''
<reticle name="Mil-Dot Reticle" size-x="12mrad" size-y="12mrad" zero-x="6mrad" zero-y="6mrad">
  <elements>
    <reticle-line start-x="-5mrad" start-y="0mrad" end-x="5mrad" end-y="0mrad" line-width="0.01mrad" line-color="black" />
    <reticle-circle center-x="0mrad" center-y="-4mrad" radius="0.1mrad" fill="true" line-width="0.01mrad" color="black" />
  </elements>
  <bdc>
    <bdc position-x="0mrad" position-y="-1mrad" text-offset="1mrad" text-height="0.3mrad" />
    <bdc position-x="0mrad" position-y="-2mrad" text-offset="1mrad" text-height="0.3mrad" />
  </bdc>
</reticle>
''';

void main() {
  group('parseAngleMrad', () {
    test('milliradians pass through', () {
      expect(parseAngleMrad('12mrad'), 12);
      expect(parseAngleMrad('-0.25mrad'), -0.25);
      expect(parseAngleMrad('1e-2mrad'), closeTo(0.01, 1e-12));
      expect(parseAngleMrad('12 mrad'), 12);
    });

    test('minutes of angle', () {
      // 1 MOA = 1/60 degree = 0.29088821 mrad
      expect(parseAngleMrad('1moa'), closeTo(0.29088821, 1e-8));
      expect(parseAngleMrad('3.4377moa'), closeTo(1.0, 1e-4));
    });

    test('"mil" is the NATO mil (1/6400 circle), not the milliradian', () {
      expect(parseAngleMrad('1mil'), closeTo(0.98174770, 1e-8));
      expect(parseAngleMrad('6400mil'), closeTo(2000 * math.pi, 1e-9));
    });

    test('radians and degrees', () {
      expect(parseAngleMrad('0.001rad'), closeTo(1, 1e-12));
      expect(parseAngleMrad('1deg'), closeTo(17.4532925, 1e-6));
      expect(parseAngleMrad('1°'), closeTo(17.4532925, 1e-6));
    });

    test('linear-per-distance units', () {
      expect(parseAngleMrad('10cm/100m'), closeTo(1.0, 1e-6));
      expect(parseAngleMrad('3.6in/100yd'), closeTo(1.0, 1e-6));
    });

    test('rejects a missing or unknown unit', () {
      expect(() => parseAngleMrad('12'), throwsA(isA<ReticleFormatException>()));
      expect(
        () => parseAngleMrad('12furlong'),
        throwsA(isA<ReticleFormatException>()),
      );
      expect(
        () => parseAngleMrad('abcmrad'),
        throwsA(isA<ReticleFormatException>()),
      );
    });
  });

  group('ReticleFile.parse', () {
    test('reads name, extent and hold points', () {
      final r = ReticleFile.parse(_milDot);
      expect(r.name, 'Mil-Dot Reticle');
      expect(r.halfExtentMrad, 6);
      expect(r.holdPoints, hasLength(2));
      // Holdovers are negative y in the file (y up) and positive in SVG.
      expect(r.holdPoints[0].yMrad, 1);
      expect(r.holdPoints[1].yMrad, 2);
      expect(r.holdPoints[0].textOffsetMrad, 1);
    });

    test('produces an origin-centred SVG with y flipped and theme colours', () {
      final svg = ReticleFile.parse(_milDot).toSvg();
      expect(svg, contains('viewBox="-6 -6 12 12"'));
      expect(
        svg,
        contains(
          '<line x1="-5" y1="0" x2="5" y2="0" stroke="onSurface" '
          'stroke-width="0.01"/>',
        ),
      );
      // The dot 4 mrad below the centre lands at cy = +4.
      expect(
        svg,
        contains(
          '<circle cx="0" cy="4" r="0.1" fill="onSurface" stroke="onSurface" '
          'stroke-width="0.01"/>',
        ),
      );
    });

    test('an off-centre zero still gives a symmetric view around the origin', () {
      final r = ReticleFile.parse('''
<reticle name="x" size-x="10mrad" size-y="20mrad" zero-x="5mrad" zero-y="4mrad">
  <elements><reticle-line start-x="0mrad" start-y="0mrad" end-x="0mrad" end-y="-16mrad"/></elements>
</reticle>''');
      expect(r.halfExtentMrad, 16);
      expect(r.toSvg(), contains('viewBox="-16 -16 32 32"'));
      expect(r.toSvg(), contains('y2="16"'));
    });

    test('converts MOA coordinates to milliradians', () {
      final svg = ReticleFile.parse('''
<reticle name="x" size-x="40moa" size-y="40moa" zero-x="20moa" zero-y="20moa">
  <elements><reticle-circle center-x="0moa" center-y="-10moa" radius="1moa"/></elements>
</reticle>''').toSvg();
      expect(svg, contains('cy="2.90888"'));
      expect(svg, contains('r="0.29089"'));
      expect(svg, contains('fill="none"'));
    });

    test('fill is true only for lowercase "true", as in the reference reader', () {
      final svg = ReticleFile.parse('''
<reticle name="x" size-x="2mrad" size-y="2mrad" zero-x="1mrad" zero-y="1mrad">
  <elements><reticle-circle center-x="0mrad" center-y="0mrad" radius="0.1mrad" fill="True"/></elements>
</reticle>''').toSvg();
      expect(svg, contains('fill="none"'));
    });

    test('rectangle grows right and down from its top-left corner', () {
      final svg = ReticleFile.parse('''
<reticle name="x" size-x="4mrad" size-y="4mrad" zero-x="2mrad" zero-y="2mrad">
  <elements><reticle-rectangle position-x="-1mrad" position-y="1mrad" size-x="2mrad" size-y="0.5mrad" fill="true" color="red"/></elements>
</reticle>''').toSvg();
      expect(
        svg,
        contains(
          '<rect x="-1" y="-1" width="2" height="0.5" fill="red" stroke="none"/>',
        ),
      );
    });

    test('text keeps its anchor and is escaped', () {
      final svg = ReticleFile.parse('''
<reticle name="x" size-x="4mrad" size-y="4mrad" zero-x="2mrad" zero-y="2mrad">
  <elements><reticle-text position-x="-0.5mrad" position-y="-1mrad" text-height="0.3mrad" text="2 &lt; 3" anchor="Right" text-color="black"/></elements>
</reticle>''').toSvg();
      expect(
        svg,
        contains(
          '<text x="-0.5" y="1" font-size="0.3" text-anchor="end" '
          'fill="onSurface">2 &lt; 3</text>',
        ),
      );
    });

    test('a filled path is closed and unstroked; arcs keep their flags', () {
      final svg = ReticleFile.parse('''
<reticle name="x" size-x="6mrad" size-y="6mrad" zero-x="3mrad" zero-y="3mrad">
  <elements>
    <reticle-path fill="true" color="black">
      <elements>
        <reticle-path-move-to position-x="-1mrad" position-y="-2mrad" />
        <reticle-path-line-to position-x="0mrad" position-y="0mrad" />
        <reticle-path-line-to position-x="1mrad" position-y="-2mrad" />
      </elements>
    </reticle-path>
    <reticle-path line-width="0.05mrad" line-style="Dashed">
      <elements>
        <reticle-path-move-to position-x="2mrad" position-y="0mrad" />
        <reticle-path-arc position-x="-2mrad" position-y="0mrad" radius="2mrad" clockwise="false" major-arc="true" />
      </elements>
    </reticle-path>
  </elements>
</reticle>''').toSvg();
      expect(
        svg,
        contains('<path d="M-1 2 L0 0 L1 2 Z" fill="onSurface" stroke="none"/>'),
      );
      expect(
        svg,
        contains(
          '<path d="M2 0 A2 2 0 1 0 -2 0" fill="none" stroke="onSurface" '
          'stroke-width="0.05" stroke-dasharray="0.2 0.15"/>',
        ),
      );
    });

    test('white maps to the surface role; unsafe colours fall back', () {
      final svg = ReticleFile.parse('''
<reticle name="x" size-x="2mrad" size-y="2mrad" zero-x="1mrad" zero-y="1mrad">
  <elements>
    <reticle-circle center-x="0mrad" center-y="0mrad" radius="0.1mrad" fill="true" color="white"/>
    <reticle-line start-x="0mrad" start-y="0mrad" end-x="1mrad" end-y="0mrad" line-color="red&quot;/&gt;&lt;script"/>
    <reticle-line start-x="0mrad" start-y="0mrad" end-x="1mrad" end-y="0mrad" line-color="#ff8800"/>
  </elements>
</reticle>''').toSvg();
      expect(svg, contains('fill="surface"'));
      expect(svg, isNot(contains('script')));
      expect(svg, contains('stroke="#ff8800"'));
    });

    test('ignores comments, the XML declaration and unknown elements', () {
      final r = ReticleFile.parse('''
<?xml version="1.0" encoding="utf-8"?>
<!-- <reticle-line start-x="9mrad"/> -->
<reticle name="x" size-x="2mrad" size-y="2mrad" zero-x="1mrad" zero-y="1mrad" vertical-click="0.1mrad">
  <elements><reticle-line start-x="0mrad" start-y="0mrad" end-x="1mrad" end-y="0mrad"/></elements>
  <ammunition bullet-weight="9.8g" />
  <vertical-scale name="t"><marks><turret-mark name="1" angle="0mrad" /></marks></vertical-scale>
</reticle>''');
      expect(RegExp('<line').allMatches(r.toSvg()), hasLength(1));
      expect(r.holdPoints, isEmpty);
    });

    test('rejects files that are not reticles', () {
      for (final bad in [
        '',
        'hello',
        '<svg></svg>',
        '<reticle name="x"><elements/></reticle>',
        '<reticle name="x" size-x="2mrad" size-y="2mrad"><elements/></reticle>',
        '<reticle name="x" size-x="2mrad" size-y="2mrad"><elements>'
            '<reticle-line start-x="0mrad"/></elements></reticle>',
      ]) {
        expect(
          () => ReticleFile.parse(bad),
          throwsA(isA<ReticleFormatException>()),
          reason: bad,
        );
      }
    });
  });

  group('reticleIdFromName', () {
    test('keeps ordinary names and strips the extension', () {
      expect(reticleIdFromName('Mil-Dot Reticle'), 'Mil-Dot Reticle');
      expect(reticleIdFromName('  h58.reticle '), 'h58');
      expect(reticleIdFromName('ACOG-TA31.RETICLE'), 'ACOG-TA31');
    });

    test('removes path and control characters', () {
      expect(reticleIdFromName('a/b\\c:d*e?f"g<h>i|j'), 'a b c d e f g h i j');
      expect(reticleIdFromName('  \t\n '), '');
    });

    test('caps the length', () {
      expect(reticleIdFromName('x' * 200), hasLength(60));
    });
  });
}
