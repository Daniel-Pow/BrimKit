// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Daniel-Pow
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

const sr = 44100;

/// Writes a synthesised tone to a temporary WAV file.
Future<String> tone(double f, int ms, {bool piano = false}) async {
  final file = File('${(await getTemporaryDirectory()).path}/t_${f.round()}_${ms}_$piano.wav');
  if (await file.exists()) return file.path;
  final n = sr * ms ~/ 1000;
  final d = ByteData(44 + n * 2);
  void tag(int o, String s) { for (var i = 0; i < 4; i++) { d.setUint8(o + i, s.codeUnitAt(i)); } }
  void u32(int o, int v) => d.setUint32(o, v, Endian.little);
  void u16(int o, int v) => d.setUint16(o, v, Endian.little);
  tag(0, 'RIFF'); u32(4, 36 + n * 2); tag(8, 'WAVE'); tag(12, 'fmt '); u32(16, 16);
  u16(20, 1); u16(22, 1); u32(24, sr); u32(28, sr * 2); u16(32, 2); u16(34, 16);
  tag(36, 'data'); u32(40, n * 2);
  for (var i = 0; i < n; i++) {
    final t = i / sr, w = 2 * pi * f * t;
    final s = piano ? (sin(w) + .5 * sin(2 * w) + .25 * sin(3 * w)) / 1.75 * exp(-3 * t) : sin(w) * exp(-60 * t);
    final fade = min(1.0, min(i / 200, (n - i) / 400));
    d.setInt16(44 + i * 2, (s * fade * 28000).toInt(), Endian.little);
  }
  await file.writeAsBytes(d.buffer.asUint8List());
  return file.path;
}

double? pitch(Int16List b) {
  var e = 0.0;
  for (final v in b) { e += v * v; }
  if (sqrt(e / b.length) < 300) return null;
  const lo = sr ~/ 1500, hi = sr ~/ 50;
  final c = Float64List(hi + 2);
  for (var l = lo; l <= hi + 1; l++) {
    var x = 0.0, a = 0.0, d = 0.0;
    for (var i = 0; i < b.length - l; i++) {
      final p = b[i], q = b[i + l];
      x += p * q; a += p * p; d += q * q;
    }
    c[l] = x / sqrt(a * d + 1);
  }
  var best = 0.0;
  for (var l = lo; l <= hi; l++) { best = max(best, c[l]); }
  if (best < .6) return null;
  for (var l = lo + 1; l <= hi; l++) {
    if (c[l] > best * .9 && c[l] >= c[l - 1] && c[l] >= c[l + 1]) {
      final den = c[l - 1] - 2 * c[l] + c[l + 1];
      return sr / (l + (den == 0 ? 0 : .5 * (c[l - 1] - c[l + 1]) / den));
    }
  }
  return null;
}
