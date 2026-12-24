import 'dart:io';
import 'dart:typed_data';

import 'package:tabloom/core/grid_omr.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stdout.writeln('Usage: dart run tool/grid_smoke.dart <page.png> [...]');
    return;
  }
  for (final path in args) {
    final sw = Stopwatch()..start();
    final bytes = await File(path).readAsBytes();
    final Uint8List data = bytes;
    final result = GridOmr.analyzeBytes(data, const <OcrToken>[]);
    sw.stop();
    if (result == null) {
      stdout.writeln('${_name(path)}: null (${sw.elapsedMilliseconds} ms)');
    } else {
      stdout.writeln(
        '${_name(path)}: systems=${result.systems} bars=${result.barlines} '
        'measures=${result.measures} ms=${sw.elapsedMilliseconds}',
      );
    }
  }
}

String _name(String path) => path.replaceAll('\\', '/').split('/').last;
