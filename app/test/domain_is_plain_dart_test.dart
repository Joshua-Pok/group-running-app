import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Keeps lib/domain free of Flutter, so its logic stays quick to test.
void main() {
  test('lib/domain never imports Flutter', () {
    final flutterImport = RegExp(
      r'''^\s*(import|export)\s+['"](package:flutter|dart:ui)''',
      multiLine: true,
    );
    final offenders = Directory('lib/domain')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) => flutterImport.hasMatch(file.readAsStringSync()))
        .map((file) => file.path)
        .toList();

    expect(offenders, isEmpty);
  });
}
