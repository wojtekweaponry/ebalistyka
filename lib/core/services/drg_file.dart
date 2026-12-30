// Reader for `.drg` custom drag function files (the QuickTARGET text format
// that Lapua publishes its radar-measured drag curves in).
//
//   CFM, <name>, <weight kg>, <diameter m>[, <length m>[, <source>]]
//   <Cd> <Mach>
//   <Cd> <Mach>
//   ...
//
// Pure Dart, so it can be unit tested without the app.

class DrgFormatException implements Exception {
  DrgFormatException(this.message);

  final String message;

  @override
  String toString() => 'DrgFormatException: $message';
}

typedef DragPoint = ({double mach, double cd});

class DrgFile {
  const DrgFile({
    required this.name,
    required this.weightKg,
    required this.diameterM,
    required this.lengthM,
    required this.points,
  });

  final String name;
  final double weightKg;
  final double diameterM;

  /// Bullet length in metres, or null when the file does not give one.
  final double? lengthM;

  /// Drag points sorted by ascending Mach number, one per Mach value.
  final List<DragPoint> points;

  static DrgFile parse(String text) {
    final lines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) throw DrgFormatException('The file is empty');

    final header = lines.first.split(',');
    if (header.length < 4) {
      throw DrgFormatException('The first line needs at least 4 values');
    }
    final kind = header[0].replaceAll('\uFEFF', '').trim();
    if (kind != 'CFM' && kind != 'BRL') {
      throw DrgFormatException('Only CFM or BRL drag files are supported');
    }
    final weightKg = double.tryParse(header[2].trim());
    final diameterM = double.tryParse(header[3].trim());
    if (weightKg == null || diameterM == null) {
      throw DrgFormatException('Cannot read the bullet weight or diameter');
    }
    double? lengthM;
    if (header.length > 4) {
      final l = double.tryParse(header[4].trim());
      if (l != null && l > 0) lengthM = l;
    }

    final byMach = <double, double>{};
    for (final line in lines.skip(1)) {
      final parts = line.split(RegExp(r'[ \t]+'));
      if (parts.length != 2) continue;
      final cd = double.tryParse(parts[0]);
      final mach = double.tryParse(parts[1]);
      if (cd == null || mach == null) continue;
      if (!cd.isFinite || !mach.isFinite || cd <= 0 || mach < 0) continue;
      byMach[mach] = cd;
    }
    if (byMach.length < 2) {
      throw DrgFormatException('The file has fewer than two drag points');
    }
    final machs = byMach.keys.toList()..sort();

    return DrgFile(
      name: header[1].trim(),
      weightKg: weightKg,
      diameterM: diameterM,
      lengthM: lengthM,
      points: [for (final m in machs) (mach: m, cd: byMach[m]!)],
    );
  }
}

/// Thins [points] (sorted by Mach) down to at most [maxPoints], always
/// keeping the first and last, by repeatedly dropping the point that a
/// straight line between its neighbours reproduces best. That keeps the
/// detail around the transonic drag rise and sheds points where the curve is
/// nearly straight.
List<DragPoint> reduceDragPoints(List<DragPoint> points, int maxPoints) {
  assert(maxPoints >= 2, 'maxPoints must be at least 2');
  final kept = List<DragPoint>.of(points);
  while (kept.length > maxPoints) {
    var bestIndex = 1;
    var bestError = double.infinity;
    for (var i = 1; i < kept.length - 1; i++) {
      final a = kept[i - 1];
      final b = kept[i + 1];
      final t = (kept[i].mach - a.mach) / (b.mach - a.mach);
      final error = (a.cd + (b.cd - a.cd) * t - kept[i].cd).abs();
      if (error < bestError) {
        bestError = error;
        bestIndex = i;
      }
    }
    kept.removeAt(bestIndex);
  }
  return kept;
}
