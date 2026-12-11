import 'dart:io';

import 'package:test/test.dart';

void main() {
  // `main`'s return value is ignored by the Dart VM. Every failure used to exit
  // 0, so neither CI nor the live check could ever fail.
  test('the command line exits with the code a command returns', () async {
    final result = await Process.run('dart', ['run', 'bin/pack.dart']);

    expect(result.exitCode, 64);
  });

  // The command line has no web view. A recipe that needs one is skipped, not
  // failed, so the daily live check does not open an issue for it.
  test('live skips a recipe that needs a web view and still exits 0', () async {
    final result =
        await Process.run('dart', ['run', 'bin/pack.dart', 'live', 'vidfast']);

    expect(result.stdout, contains('skip  vidfast (needs a web view)'));
    expect(result.exitCode, 0);
  });
}
