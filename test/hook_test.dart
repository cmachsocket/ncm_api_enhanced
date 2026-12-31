// Hook tests using the official hooks+code_assets test harness.
//
// Run with:
//   flutter test test/hook_test.dart --timeout=5x
//
// Tagged `hook` so CI can run it in a dedicated job with a Rust toolchain.

@Tags(<String>['hook'])
library;

import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../hook/build.dart' as hook;

void main() {
  test('hook emits the Rust cdylib for the host target', () async {
    await testCodeBuildHook(
      mainMethod: hook.main,
      targetOS: OS.current,
      targetArchitecture: Architecture.current,
      check: (input, output) {
        final assets = output.assets.code.toList();
        expect(assets, hasLength(1));
        final asset = assets.single;
        expect(
          asset.id,
          'package:ncm_api_enhanced/native/ncm_api_enhanced.dart',
        );
        expect(asset.linkMode, isA<DynamicLoadingBundled>());
        expect(asset.file, isNotNull);
        final file = File.fromUri(asset.file!);
        expect(file.existsSync(), isTrue);
        expect(file.statSync().size, greaterThan(1024));
      },
    );
  }, timeout: const Timeout(Duration(minutes: 15)));

  test('hook rejects unsupported targets', () async {
    await expectLater(
      () => testCodeBuildHook(
        mainMethod: hook.main,
        targetOS: OS.fuchsia,
        targetArchitecture: Architecture.x64,
        check: (input, output) {},
      ),
      throwsA(isA<UnsupportedError>()),
    );
    await expectLater(
      () => testCodeBuildHook(
        mainMethod: hook.main,
        targetOS: OS.linux,
        targetArchitecture: Architecture.ia32,
        check: (input, output) {},
      ),
      throwsA(isA<UnsupportedError>()),
    );
  });
}
