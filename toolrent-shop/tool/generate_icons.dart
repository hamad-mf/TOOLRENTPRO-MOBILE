/// Generates every Android launcher icon from the approved logo.
///
/// Why a script: the repo is pushed through a text-only channel,
/// so binary PNGs cannot be committed by the tooling that opens
/// PRs. The logo source ships as base64 text
/// (assets/logo.png.b64, same pattern as the PDF fonts) and this
/// script materialises the binary icons locally:
///
///   cd toolrent-shop
///   flutter pub get
///   dart run tool/generate_icons.dart
///   git add android/app/src/main/res
///   git commit -m "chore: generated launcher icons"
///
/// Outputs (all under android/app/src/main/res):
/// - mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png
///   (48/72/96/144/192, full-bleed blue, no white corners)
/// - same densities ic_launcher_round.png (circular mask)
/// - same densities ic_launcher_foreground.png at adaptive-icon
///   sizes (108/162/216/324/432): white tools on transparency,
///   scaled into the ~66% adaptive safe zone. Paired with
///   mipmap-anydpi-v26/ic_launcher{,_round}.xml and the
///   #0361EB background in values/ic_launcher_background.xml.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Exact blue sampled from the old logo; adaptive background.
const _blueR = 0x03;
const _blueG = 0x61;
const _blueB = 0xEB;

const _legacySizes = <String, int>{
  'mdpi': 48,
  'hdpi': 72,
  'xhdpi': 96,
  'xxhdpi': 144,
  'xxxhdpi': 192,
};

/// Adaptive icon canvas is 108dp at mdpi.
const _adaptiveSizes = <String, int>{
  'mdpi': 108,
  'hdpi': 162,
  'xhdpi': 216,
  'xxhdpi': 324,
  'xxxhdpi': 432,
};

void main() {
  final root = _findShopRoot();
  final encoded = File('$root/assets/logo.png.b64').readAsStringSync();
  final source = img.decodePng(
    base64Decode(encoded.replaceAll(RegExp(r'\s'), '')),
  );
  if (source == null) {
    stderr.writeln('Could not decode assets/logo.png.b64');
    exit(1);
  }

  final fullBleed = _fullBleed(source);
  final foreground = _toolsOnTransparent(source);

  for (final entry in _legacySizes.entries) {
    final dir = Directory('$root/android/app/src/main/res/mipmap-${entry.key}')
      ..createSync(recursive: true);
    _writePng(
      '${dir.path}/ic_launcher.png',
      img.copyResize(
        fullBleed,
        width: entry.value,
        height: entry.value,
        interpolation: img.Interpolation.cubic,
      ),
    );
    _writePng(
      '${dir.path}/ic_launcher_round.png',
      _circularMask(
        img.copyResize(
          fullBleed,
          width: entry.value,
          height: entry.value,
          interpolation: img.Interpolation.cubic,
        ),
      ),
    );
  }

  for (final entry in _adaptiveSizes.entries) {
    final dir = Directory('$root/android/app/src/main/res/mipmap-${entry.key}')
      ..createSync(recursive: true);
    _writePng(
      '${dir.path}/ic_launcher_foreground.png',
      _padToSafeZone(foreground, entry.value),
    );
  }

  stdout.writeln(
    'Launcher icons generated under '
    'android/app/src/main/res/mipmap-*',
  );
  stdout.writeln('Commit them: git add android/app/src/main/res');
}

String _findShopRoot() {
  for (final candidate in ['.', 'toolrent-shop']) {
    if (File('$candidate/assets/logo.png.b64').existsSync()) {
      return candidate;
    }
  }
  stderr.writeln(
    'Run from the toolrent-shop folder (or repo root):\n'
    '  cd toolrent-shop && dart run tool/generate_icons.dart',
  );
  exit(1);
}

void _writePng(String path, img.Image image) {
  File(path).writeAsBytesSync(img.encodePng(image));
  stdout.writeln('  $path (${image.width}x${image.height})');
}

bool _isBlue(img.Pixel p) => p.b > 150 && p.b > p.r + 50;

bool _isNearWhite(img.Pixel p) => p.r > 235 && p.g > 235 && p.b > 235;

/// Normalises the background to the exact brand blue and floods
/// the white rounded corners (connected to the border) with blue
/// so legacy icons are full-bleed with no white border. The white
/// tools are enclosed by blue, so the flood never reaches them.
img.Image _fullBleed(img.Image source) {
  final image = img.Image.from(source);
  for (final p in image) {
    if (_isBlue(p)) {
      p
        ..r = _blueR
        ..g = _blueG
        ..b = _blueB;
    }
  }

  final w = image.width;
  final h = image.height;
  final visited = Uint8List(w * h);
  final stack = <int>[];
  void seed(int x, int y) {
    final i = y * w + x;
    if (visited[i] == 0 && _isNearWhite(image.getPixel(x, y))) {
      visited[i] = 1;
      stack.add(i);
    }
  }

  for (var x = 0; x < w; x++) {
    seed(x, 0);
    seed(x, h - 1);
  }
  for (var y = 0; y < h; y++) {
    seed(0, y);
    seed(w - 1, y);
  }
  while (stack.isNotEmpty) {
    final i = stack.removeLast();
    final x = i % w;
    final y = i ~/ w;
    image.getPixel(x, y)
      ..r = _blueR
      ..g = _blueG
      ..b = _blueB;
    if (x > 0) seed(x - 1, y);
    if (x < w - 1) seed(x + 1, y);
    if (y > 0) seed(x, y - 1);
    if (y < h - 1) seed(x, y + 1);
  }
  return image;
}

/// White/grey tool artwork on transparency for the adaptive
/// foreground: low-saturation bright pixels become white with
/// alpha from brightness, blue becomes fully transparent.
img.Image _toolsOnTransparent(img.Image source) {
  final image = img.Image(
    width: source.width,
    height: source.height,
    numChannels: 4,
  );
  var minX = source.width;
  var minY = source.height;
  var maxX = 0;
  var maxY = 0;
  for (var y = 0; y < source.height; y++) {
    for (var x = 0; x < source.width; x++) {
      final p = source.getPixel(x, y);
      final maxC = [p.r, p.g, p.b].reduce((a, b) => a > b ? a : b);
      final minC = [p.r, p.g, p.b].reduce((a, b) => a < b ? a : b);
      final lum = (p.r + p.g + p.b) ~/ 3;
      // Tools/gear are white or light grey (low saturation,
      // bright). Blue background and anti-aliased blue edges are
      // saturated, so they stay transparent.
      if (maxC - minC < 40 && lum > 150) {
        final alpha = ((lum - 150) * 255 ~/ 105).clamp(0, 255);
        image.setPixelRgba(x, y, 255, 255, 255, alpha);
        if (alpha > 128) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
  }
  // Crop to the artwork so safe-zone scaling is predictable.
  return img.copyCrop(
    image,
    x: minX,
    y: minY,
    width: maxX - minX + 1,
    height: maxY - minY + 1,
  );
}

/// Scales artwork into the centre ~60% of a square transparent
/// canvas (the adaptive-icon safe zone visible under any mask).
img.Image _padToSafeZone(img.Image artwork, int canvas) {
  final target = (canvas * 0.60).round();
  final scale =
      target /
      (artwork.width > artwork.height ? artwork.width : artwork.height);
  final resized = img.copyResize(
    artwork,
    width: (artwork.width * scale).round(),
    height: (artwork.height * scale).round(),
    interpolation: img.Interpolation.cubic,
  );
  final out = img.Image(width: canvas, height: canvas, numChannels: 4);
  img.compositeImage(
    out,
    resized,
    dstX: (canvas - resized.width) ~/ 2,
    dstY: (canvas - resized.height) ~/ 2,
  );
  return out;
}

img.Image _circularMask(img.Image source) {
  final size = source.width;
  final out = img.Image(width: size, height: size, numChannels: 4);
  final centre = size / 2;
  final radius = size / 2;
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final dx = x + 0.5 - centre;
      final dy = y + 0.5 - centre;
      final dist = (dx * dx + dy * dy);
      // 1px feathered edge.
      final alpha = dist <= (radius - 1) * (radius - 1)
          ? 255
          : dist >= radius * radius
          ? 0
          : 128;
      if (alpha > 0) {
        final p = source.getPixel(x, y);
        out.setPixelRgba(x, y, p.r, p.g, p.b, alpha);
      }
    }
  }
  return out;
}
