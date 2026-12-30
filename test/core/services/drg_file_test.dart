// Unit tests for the .drg drag file reader. Pure Dart.

import 'package:test/test.dart';
import 'package:ebalistyka/core/services/drg_file.dart';

const _sample = '''
CFM, Test 40gr, 0.00259, 0.00569, 0.0125, radar
0.300 2.000
0.230\t0.500
0.250 0.900
0.380 1.100

0.210 0.000
''';

void main() {
  group('DrgFile.parse', () {
    test('reads the header and sorts the points by Mach', () {
      final f = DrgFile.parse(_sample);
      expect(f.name, 'Test 40gr');
      expect(f.weightKg, 0.00259);
      expect(f.diameterM, 0.00569);
      expect(f.lengthM, 0.0125);
      expect(f.points.map((p) => p.mach), [0.0, 0.5, 0.9, 1.1, 2.0]);
      expect(f.points.map((p) => p.cd), [0.21, 0.23, 0.25, 0.38, 0.3]);
    });

    test('accepts Windows line endings, a BOM and a missing length', () {
      final f = DrgFile.parse(
        '\uFEFFCFM, A, 0.0026, 0.0057\r\n0.2 0.5\r\n0.3 1.0\r\n',
      );
      expect(f.lengthM, isNull);
      expect(f.points, hasLength(2));
    });

    test('a repeated Mach value keeps the last one', () {
      final f = DrgFile.parse('CFM, A, 0.0026, 0.0057\n0.2 0.5\n0.25 0.5\n0.3 1\n');
      expect(f.points, hasLength(2));
      expect(f.points.first.cd, 0.25);
    });

    test('skips lines that are not two numbers', () {
      final f = DrgFile.parse(
        'BRL, A, 0.0026, 0.0057\nfoo bar\n0.2 0.5 9\n0.2 0.5\n-1 0.7\n0.3 1\n',
      );
      expect(f.points, hasLength(2));
    });

    test('rejects other files', () {
      for (final bad in [
        '',
        'hello world',
        'XYZ, A, 0.0026, 0.0057\n0.2 0.5\n0.3 1\n',
        'CFM, A, 0.0026\n0.2 0.5\n0.3 1\n',
        'CFM, A, heavy, 0.0057\n0.2 0.5\n0.3 1\n',
        'CFM, A, 0.0026, 0.0057\n0.2 0.5\n',
      ]) {
        expect(
          () => DrgFile.parse(bad),
          throwsA(isA<DrgFormatException>()),
          reason: bad,
        );
      }
    });
  });

  group('reduceDragPoints', () {
    test('leaves a short table alone', () {
      final pts = DrgFile.parse(_sample).points;
      expect(reduceDragPoints(pts, 100), pts);
    });

    test('drops the points a straight line already explains', () {
      // Flat, then a kink at Mach 1, then flat: the kink must survive.
      final pts = <DragPoint>[
        for (var i = 0; i <= 10; i++) (mach: i / 10, cd: 0.2),
        (mach: 1.05, cd: 0.4),
        for (var i = 11; i <= 20; i++) (mach: i / 10, cd: 0.3),
      ];
      final reduced = reduceDragPoints(pts, 6);
      expect(reduced, hasLength(6));
      expect(reduced.first, pts.first);
      expect(reduced.last, pts.last);
      expect(reduced.any((p) => p.mach == 1.05), isTrue);
      expect(reduced.any((p) => p.mach == 1.0), isTrue);
      expect(reduced.any((p) => p.mach == 1.1), isTrue);
    });
  });
}
