import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const int _size = 1024;

// Renk paleti (ARGB)
const int _bgEmerald = 0xFF0F766E;
const int _cellWhite = 0xFFF2FAF9;
const int _cellAccent = 0xFFD9F2EE;
const int _coinGold = 0xFFF59E0B;
const int _coinGoldLight = 0xFFFBBF24;
const int _coinGoldRim = 0xFFB45309;
const int _coinTeal = 0xFF0D9488;
const int _symbolDark = 0xFF0F5952;

void main() {
  Directory('assets/icon').createSync(recursive: true);

  final logoCanvas = _Canvas(_size, _size);
  _drawLogo(logoCanvas, withBackground: true, scale: 1.0);
  File('assets/icon/ortak_logo.png').writeAsBytesSync(logoCanvas.encodePng());

  final splashCanvas = _Canvas(_size, _size);
  _drawLogo(splashCanvas, withBackground: false, scale: 0.72);
  File('assets/icon/ortak_splash.png')
      .writeAsBytesSync(splashCanvas.encodePng());

  // Android legacy mipmap ikonları (48, 72, 96, 144, 192 px)
  const legacySizes = {
    'mdpi': 48,
    'hdpi': 72,
    'xhdpi': 96,
    'xxhdpi': 144,
    'xxxhdpi': 192,
  };
  for (final entry in legacySizes.entries) {
    final dir = 'android/app/src/main/res/mipmap-${entry.key}';
    Directory(dir).createSync(recursive: true);
    File('$dir/ic_launcher.png')
        .writeAsBytesSync(logoCanvas.downscale(entry.value).encodePng());
  }

  // Android adaptive foreground (108, 162, 216, 324, 432 px)
  const fgSizes = {
    'mdpi': 108,
    'hdpi': 162,
    'xhdpi': 216,
    'xxhdpi': 324,
    'xxxhdpi': 432,
  };
  for (final entry in fgSizes.entries) {
    final dir = 'android/app/src/main/res/drawable-${entry.key}';
    Directory(dir).createSync(recursive: true);
    File('$dir/ic_launcher_foreground.png')
        .writeAsBytesSync(splashCanvas.downscale(entry.value).encodePng());
  }

  Directory('android/app/src/main/res/mipmap-anydpi-v26')
      .createSync(recursive: true);
  File('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml')
      .writeAsStringSync('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
  <background android:drawable="@color/ic_launcher_background" />
  <foreground android:drawable="@drawable/ic_launcher_foreground" />
</adaptive-icon>
''');

  File('android/app/src/main/res/values/colors.xml')
      .writeAsStringSync('''<?xml version="1.0" encoding="utf-8"?>
<resources>
  <color name="ic_launcher_background">#0F766E</color>
</resources>
''');

  stdout.writeln(
    'Generated assets/icon/ortak_logo.png, ortak_splash.png, and Android launcher icons.',
  );
}

void _drawLogo(
  _Canvas canvas, {
  required bool withBackground,
  required double scale,
}) {
  if (withBackground) {
    canvas.fillRoundedRect(
      0,
      0,
      _size.toDouble(),
      _size.toDouble(),
      0,
      _bgEmerald,
    );
  }

  final gridSize = _size * 0.70 * scale;
  final gap = gridSize * 0.085;
  final cellSize = (gridSize - gap) / 2;
  final startX = (_size - gridSize) / 2;
  final startY = (_size - gridSize) / 2;
  final cellRadius = cellSize * 0.24;

  // 2x2 Yuvarlatılmış ızgara hücreleri
  final tlX = startX;
  final tlY = startY;
  final trX = startX + cellSize + gap;
  final trY = startY;
  final blX = startX;
  final blY = startY + cellSize + gap;
  final brX = startX + cellSize + gap;
  final brY = startY + cellSize + gap;

  canvas.fillRoundedRect(tlX, tlY, cellSize, cellSize, cellRadius, _cellWhite);
  canvas.fillRoundedRect(trX, trY, cellSize, cellSize, cellRadius, _cellAccent);
  canvas.fillRoundedRect(blX, blY, cellSize, cellSize, cellRadius, _cellAccent);
  canvas.fillRoundedRect(brX, brY, cellSize, cellSize, cellRadius, _cellWhite);

  // Sol üst hücre: 1 büyük madeni para + ₺ sembolü
  final c1x = tlX + cellSize / 2;
  final c1y = tlY + cellSize / 2;
  final rLarge = cellSize * 0.30;
  _drawCoin(canvas, c1x, c1y, rLarge, _coinGoldRim, _coinGold, _coinGoldLight);
  _drawLiraSymbol(canvas, c1x, c1y, rLarge * 0.56, _symbolDark);

  // Sağ üst hücre: 2 madeni para
  final rMed = cellSize * 0.21;
  _drawCoin(
    canvas,
    trX + cellSize * 0.37,
    trY + cellSize * 0.42,
    rMed,
    _bgEmerald,
    _coinTeal,
    _coinTeal,
  );
  _drawCoin(
    canvas,
    trX + cellSize * 0.62,
    trY + cellSize * 0.58,
    rMed,
    _coinGoldRim,
    _coinGold,
    _coinGoldLight,
  );

  // Sol alt hücre: 2 üst üste madeni para
  _drawCoin(
    canvas,
    blX + cellSize * 0.50,
    blY + cellSize * 0.61,
    rMed * 1.05,
    _coinGoldRim,
    _coinGold,
    _coinGoldLight,
  );
  _drawCoin(
    canvas,
    blX + cellSize * 0.50,
    blY + cellSize * 0.39,
    rMed * 1.05,
    _bgEmerald,
    _coinTeal,
    _coinTeal,
  );

  // Sağ alt hücre: 3 madeni para (paylaşım üçgeni)
  final rSmall = cellSize * 0.175;
  _drawCoin(
    canvas,
    brX + cellSize * 0.34,
    brY + cellSize * 0.64,
    rSmall,
    _coinGoldRim,
    _coinGold,
    _coinGoldLight,
  );
  _drawCoin(
    canvas,
    brX + cellSize * 0.66,
    brY + cellSize * 0.64,
    rSmall,
    _coinGoldRim,
    _coinGold,
    _coinGoldLight,
  );
  _drawCoin(
    canvas,
    brX + cellSize * 0.50,
    brY + cellSize * 0.36,
    rSmall,
    _bgEmerald,
    _coinTeal,
    _coinTeal,
  );
}

void _drawCoin(
  _Canvas canvas,
  double cx,
  double cy,
  double radius,
  int rimColor,
  int fillColor,
  int innerColor,
) {
  canvas.fillCircle(cx, cy, radius, rimColor);
  canvas.fillCircle(cx, cy, radius * 0.87, fillColor);
  canvas.fillCircle(cx, cy, radius * 0.72, innerColor);
}

void _drawLiraSymbol(
  _Canvas canvas,
  double cx,
  double cy,
  double size,
  int color,
) {
  final stroke = size * 0.19;
  final left = cx - size * 0.36;
  final top = cy - size * 0.72;
  final bottom = cy + size * 0.62;

  // Dikey gövde
  canvas.fillRoundedRect(left, top, stroke, bottom - top, stroke / 2, color);
  // Alt kıvrım çizgisi
  canvas.fillRoundedRect(
    left,
    bottom - stroke,
    size * 0.72,
    stroke,
    stroke / 2,
    color,
  );
  // İki eğik yatay çizgi (₺)
  canvas.drawLine(
    cx - size * 0.60,
    cy - size * 0.08,
    cx + size * 0.34,
    cy - size * 0.36,
    stroke * 0.78,
    color,
  );
  canvas.drawLine(
    cx - size * 0.60,
    cy + size * 0.24,
    cx + size * 0.34,
    cy - size * 0.04,
    stroke * 0.78,
    color,
  );
}

class _Canvas {
  _Canvas(this.width, this.height) : _pixels = Uint8List(width * height * 4);

  final int width;
  final int height;
  final Uint8List _pixels;

  void _blendPixel(int x, int y, int argb, double coverage) {
    if (x < 0 || y < 0 || x >= width || y >= height || coverage <= 0) return;
    final srcA = (((argb >> 24) & 0xFF) / 255.0) * coverage.clamp(0.0, 1.0);
    if (srcA <= 0) return;

    final srcR = (argb >> 16) & 0xFF;
    final srcG = (argb >> 8) & 0xFF;
    final srcB = argb & 0xFF;

    final idx = (y * width + x) * 4;
    final dstA = _pixels[idx + 3] / 255.0;
    final outA = srcA + dstA * (1 - srcA);
    if (outA <= 0) return;

    final dstR = _pixels[idx];
    final dstG = _pixels[idx + 1];
    final dstB = _pixels[idx + 2];

    _pixels[idx] = ((srcR * srcA + dstR * dstA * (1 - srcA)) / outA).round();
    _pixels[idx + 1] = ((srcG * srcA + dstG * dstA * (1 - srcA)) / outA)
        .round();
    _pixels[idx + 2] = ((srcB * srcA + dstB * dstA * (1 - srcA)) / outA)
        .round();
    _pixels[idx + 3] = (outA * 255).round().clamp(0, 255);
  }

  void fillRoundedRect(
    double x,
    double y,
    double w,
    double h,
    double radius,
    int argb,
  ) {
    final minX = math.max(0, x.floor() - 1);
    final maxX = math.min(width - 1, (x + w).ceil() + 1);
    final minY = math.max(0, y.floor() - 1);
    final maxY = math.min(height - 1, (y + h).ceil() + 1);
    final cx = x + w / 2;
    final cy = y + h / 2;
    final hw = w / 2 - radius;
    final hh = h / 2 - radius;

    for (var py = minY; py <= maxY; py++) {
      final dy = (py + 0.5 - cy).abs() - hh;
      for (var px = minX; px <= maxX; px++) {
        final dx = (px + 0.5 - cx).abs() - hw;
        final ox = math.max(dx, 0.0);
        final oy = math.max(dy, 0.0);
        final dist =
            math.sqrt(ox * ox + oy * oy) +
            math.min(math.max(dx, dy), 0.0) -
            radius;
        if (dist <= 0.7) {
          final cov = (0.7 - dist).clamp(0.0, 1.0);
          _blendPixel(px, py, argb, cov);
        }
      }
    }
  }

  void fillCircle(double cx, double cy, double radius, int argb) {
    final minX = math.max(0, (cx - radius - 2).floor());
    final maxX = math.min(width - 1, (cx + radius + 2).ceil());
    final minY = math.max(0, (cy - radius - 2).floor());
    final maxY = math.min(height - 1, (cy + radius + 2).ceil());

    for (var py = minY; py <= maxY; py++) {
      final dy = py + 0.5 - cy;
      for (var px = minX; px <= maxX; px++) {
        final dx = px + 0.5 - cx;
        final dist = math.sqrt(dx * dx + dy * dy) - radius;
        if (dist <= 0.7) {
          final cov = (0.7 - dist).clamp(0.0, 1.0);
          _blendPixel(px, py, argb, cov);
        }
      }
    }
  }

  void drawLine(
    double x1,
    double y1,
    double x2,
    double y2,
    double thickness,
    int argb,
  ) {
    final r = thickness / 2;
    final minX = math.max(0, (math.min(x1, x2) - r - 2).floor());
    final maxX = math.min(width - 1, (math.max(x1, x2) + r + 2).ceil());
    final minY = math.max(0, (math.min(y1, y2) - r - 2).floor());
    final maxY = math.min(height - 1, (math.max(y1, y2) + r + 2).ceil());

    final vx = x2 - x1;
    final vy = y2 - y1;
    final lenSq = vx * vx + vy * vy;

    for (var py = minY; py <= maxY; py++) {
      for (var px = minX; px <= maxX; px++) {
        final fx = px + 0.5 - x1;
        final fy = py + 0.5 - y1;
        final t = lenSq == 0
            ? 0.0
            : ((fx * vx + fy * vy) / lenSq).clamp(0.0, 1.0);
        final dx = fx - t * vx;
        final dy = fy - t * vy;
        final dist = math.sqrt(dx * dx + dy * dy) - r;
        if (dist <= 0.7) {
          final cov = (0.7 - dist).clamp(0.0, 1.0);
          _blendPixel(px, py, argb, cov);
        }
      }
    }
  }

  _Canvas downscale(int targetSize) {
    final out = _Canvas(targetSize, targetSize);
    final ratio = width / targetSize;
    for (var y = 0; y < targetSize; y++) {
      final sy0 = (y * ratio).floor();
      final sy1 = math.min(height, ((y + 1) * ratio).ceil());
      for (var x = 0; x < targetSize; x++) {
        final sx0 = (x * ratio).floor();
        final sx1 = math.min(width, ((x + 1) * ratio).ceil());
        var sumR = 0.0;
        var sumG = 0.0;
        var sumB = 0.0;
        var sumA = 0.0;
        var count = 0;
        for (var sy = sy0; sy < sy1; sy++) {
          for (var sx = sx0; sx < sx1; sx++) {
            final idx = (sy * width + sx) * 4;
            final a = _pixels[idx + 3] / 255.0;
            sumR += _pixels[idx] * a;
            sumG += _pixels[idx + 1] * a;
            sumB += _pixels[idx + 2] * a;
            sumA += a;
            count++;
          }
        }
        final outIdx = (y * targetSize + x) * 4;
        if (count > 0 && sumA > 0) {
          out._pixels[outIdx] = (sumR / sumA).round().clamp(0, 255);
          out._pixels[outIdx + 1] = (sumG / sumA).round().clamp(0, 255);
          out._pixels[outIdx + 2] = (sumB / sumA).round().clamp(0, 255);
          out._pixels[outIdx + 3] = ((sumA / count) * 255).round().clamp(
            0,
            255,
          );
        }
      }
    }
    return out;
  }

  Uint8List encodePng() {
    final raw = BytesBuilder(copy: false);
    final rowStride = width * 4;
    for (var y = 0; y < height; y++) {
      raw.addByte(0); // filter type: None
      final start = y * rowStride;
      raw.add(_pixels.sublist(start, start + rowStride));
    }
    final compressed = zlib.encode(raw.toBytes());

    final out = BytesBuilder(copy: false);
    // PNG signature
    out.add(const [137, 80, 78, 71, 13, 10, 26, 10]);

    // IHDR
    final ihdr = ByteData(13)
      ..setUint32(0, width)
      ..setUint32(4, height)
      ..setUint8(8, 8) // bit depth
      ..setUint8(9, 6) // RGBA
      ..setUint8(10, 0) // compression
      ..setUint8(11, 0) // filter
      ..setUint8(12, 0); // interlace
    _writeChunk(out, 'IHDR', ihdr.buffer.asUint8List());
    _writeChunk(out, 'IDAT', Uint8List.fromList(compressed));
    _writeChunk(out, 'IEND', Uint8List(0));
    return out.toBytes();
  }

  static void _writeChunk(BytesBuilder out, String type, Uint8List data) {
    final lenBytes = ByteData(4)..setUint32(0, data.length);
    final typeBytes = type.codeUnits;
    out.add(lenBytes.buffer.asUint8List());
    out.add(typeBytes);
    out.add(data);

    final crcInput = Uint8List(typeBytes.length + data.length)
      ..setAll(0, typeBytes)
      ..setAll(typeBytes.length, data);
    final crcBytes = ByteData(4)..setUint32(0, _crc32(crcInput));
    out.add(crcBytes.buffer.asUint8List());
  }

  static int _crc32(Uint8List bytes) {
    var crc = 0xFFFFFFFF;
    for (final b in bytes) {
      crc ^= b;
      for (var i = 0; i < 8; i++) {
        if ((crc & 1) != 0) {
          crc = (crc >> 1) ^ 0xEDB88320;
        } else {
          crc >>= 1;
        }
      }
    }
    return (~crc) & 0xFFFFFFFF;
  }
}
