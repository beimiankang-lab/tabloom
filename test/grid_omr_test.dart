import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tabloom/core/grid_omr.dart';

void main() {
  test('places OCR fret numbers on the correct strings between barlines', () {
    const width = 1320;
    const height = 900;
    final canvas = img.Image(width: width, height: height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        canvas.setPixelRgb(x, y, 255, 255, 255);
      }
    }

    const left = 100;
    const right = 1100;
    const stringYs = [200, 216, 232, 248, 264, 280];
    for (final y in stringYs) {
      for (var x = left; x <= right; x++) {
        canvas.setPixelRgb(x, y, 24, 24, 24);
      }
    }
    for (final barX in [440, 760]) {
      for (var y = stringYs.first - 4; y <= stringYs.last + 4; y++) {
        canvas.setPixelRgb(barX, y, 24, 24, 24);
        canvas.setPixelRgb(barX + 1, y, 24, 24, 24);
      }
    }

    final tokens = <OcrToken>[
      // First string, first measure: open string.
      const OcrToken(text: '0', left: 270, top: 190, right: 286, bottom: 210),
      // Third string, second measure.
      const OcrToken(text: '5', left: 580, top: 222, right: 596, bottom: 242),
      // Sixth string, third measure: a two-character fret.
      const OcrToken(text: '12', left: 900, top: 270, right: 924, bottom: 290),
      // Lyrics under the staff must not be mistaken for a fret.
      const OcrToken(text: '7', left: 300, top: 440, right: 316, bottom: 460),
    ];

    final result = GridOmr.analyzeBytes(
      Uint8List.fromList(img.encodePng(canvas)),
      tokens,
    );

    expect(result, isNotNull);
    expect(result!.systems, 1);
    expect(result.barlines, 2);
    expect(result.measures, 3);
    expect(result.placedDigits, 3);
    final rows = result.ascii.trimRight().split('\n');
    expect(rows, hasLength(6));
    expect(rows[0], contains('0'));
    expect(rows[2], contains('5'));
    expect(rows[5], contains('12'));
    expect(rows[0].split('|'), hasLength(5));
  });
}
