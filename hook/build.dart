import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';

const String _crateName = 'ncm_api_enhanced_ffi';
const String _assetName = 'native/ncm_api_enhanced.dart';

/// Builds the Rust FFI library for the target platform and registers it as a
/// Dart native asset.
Future<void> main(List<String> args) async {
  await build(args, (input, output) async {
    if (!input.config.buildCodeAssets) return;

    final config = input.config.code;
    final target = _target(config.targetOS, config.targetArchitecture);
    final crateDir = Directory.fromUri(input.packageRoot.resolve('rust/'));
    final manifest = File('${crateDir.path}/Cargo.toml');
    if (!manifest.existsSync()) {
      throw StateError(
        'ncm_api_enhanced: missing Rust crate at ${manifest.path}',
      );
    }

    final sharedDir = Directory.fromUri(input.outputDirectoryShared);
    final targetDir = Directory('${sharedDir.path}/rust-target');
    await targetDir.create(recursive: true);

    final environment = <String, String>{};
    if (config.targetOS == OS.android) {
      _configureAndroid(
        environment,
        triple: target.triple,
        apiLevel: config.android.targetNdkApi,
      );
    } else if (config.targetOS == OS.macOS) {
      await _configureMacOs(
        environment,
        triple: target.triple,
        targetVersion: config.macOS.targetVersion,
      );
    }

    final args = <String>[
      'build',
      '--release',
      '--locked',
      '--manifest-path',
      manifest.path,
      '--target',
      target.triple,
      '--target-dir',
      targetDir.path,
    ];
    final cargo = Platform.environment['CARGO'] ?? 'cargo';
    stdout.writeln('ncm_api_enhanced: ${target.triple} ${args.join(' ')}');

    final ProcessResult result;
    try {
      result = await Process.run(
        cargo,
        args,
        workingDirectory: crateDir.path,
        environment: environment,
        runInShell: Platform.isWindows,
      );
    } on ProcessException catch (error) {
      throw StateError(
        'ncm_api_enhanced: failed to run cargo (${error.message}). '
        'Install a Rust toolchain with the ${target.triple} target.',
      );
    }

    if (result.exitCode != 0) {
      throw StateError(
        'ncm_api_enhanced: cargo build failed (${result.exitCode})\n'
        '${result.stdout}\n${result.stderr}',
      );
    }

    final artifact = File(
      '${targetDir.path}/${target.triple}/release/${target.libraryName}',
    );
    if (!artifact.existsSync()) {
      throw StateError(
        'ncm_api_enhanced: cargo did not produce ${artifact.path}',
      );
    }

    final outDir = Directory.fromUri(input.outputDirectory);
    await outDir.create(recursive: true);
    final destination = File('${outDir.path}/${target.libraryName}');
    await artifact.copy(destination.path);

    output.assets.code.add(
      CodeAsset(
        package: input.packageName,
        name: _assetName,
        linkMode: DynamicLoadingBundled(),
        file: destination.uri,
      ),
    );

    output.dependencies.addAll(<Uri>[
      manifest.uri,
      File('${crateDir.path}/Cargo.lock').uri,
      File('${crateDir.path}/src/lib.rs').uri,
      File('${crateDir.path}/src/dispatch.rs').uri,
    ]);
  });
}

class _RustTarget {
  const _RustTarget(this.triple, this.libraryName);

  final String triple;
  final String libraryName;
}

_RustTarget _target(OS os, Architecture architecture) {
  final String triple;
  final String libraryName;

  if (os == OS.android) {
    libraryName = 'lib$_crateName.so';
    triple = switch (architecture) {
      Architecture.arm => 'armv7-linux-androideabi',
      Architecture.arm64 => 'aarch64-linux-android',
      Architecture.x64 => 'x86_64-linux-android',
      Architecture.ia32 => 'i686-linux-android',
      _ => throw UnsupportedError(
        'ncm_api_enhanced: unsupported Android architecture $architecture',
      ),
    };
  } else if (os == OS.linux) {
    libraryName = 'lib$_crateName.so';
    triple = switch (architecture) {
      Architecture.x64 => 'x86_64-unknown-linux-gnu',
      Architecture.arm64 => 'aarch64-unknown-linux-gnu',
      Architecture.arm => 'armv7-unknown-linux-gnueabihf',
      Architecture.riscv64 => 'riscv64gc-unknown-linux-gnu',
      _ => throw UnsupportedError(
        'ncm_api_enhanced: unsupported Linux architecture $architecture',
      ),
    };
  } else if (os == OS.macOS) {
    libraryName = 'lib$_crateName.dylib';
    triple = switch (architecture) {
      Architecture.x64 => 'x86_64-apple-darwin',
      Architecture.arm64 || Architecture.arm64e => 'aarch64-apple-darwin',
      _ => throw UnsupportedError(
        'ncm_api_enhanced: unsupported macOS architecture $architecture',
      ),
    };
  } else if (os == OS.windows) {
    libraryName = '$_crateName.dll';
    triple = switch (architecture) {
      Architecture.x64 => 'x86_64-pc-windows-msvc',
      Architecture.arm64 => 'aarch64-pc-windows-msvc',
      Architecture.ia32 => 'i686-pc-windows-msvc',
      _ => throw UnsupportedError(
        'ncm_api_enhanced: unsupported Windows architecture $architecture',
      ),
    };
  } else if (os == OS.iOS) {
    libraryName = 'lib$_crateName.dylib';
    triple = switch (architecture) {
      Architecture.arm64 => 'aarch64-apple-ios',
      Architecture.x64 => 'x86_64-apple-ios',
      _ => throw UnsupportedError(
        'ncm_api_enhanced: unsupported iOS architecture $architecture',
      ),
    };
  } else {
    throw UnsupportedError('ncm_api_enhanced: unsupported target OS $os');
  }

  return _RustTarget(triple, libraryName);
}

String _androidClangPrefix(String triple) {
  return switch (triple) {
    'armv7-linux-androideabi' => 'armv7a-linux-androideabi',
    'aarch64-linux-android' => 'aarch64-linux-android',
    'x86_64-linux-android' => 'x86_64-linux-android',
    'i686-linux-android' => 'i686-linux-android',
    _ => throw UnsupportedError('unsupported Android target $triple'),
  };
}

String _upperUnderscore(String value) =>
    value.toUpperCase().replaceAll('-', '_');

Future<void> _configureMacOs(
  Map<String, String> environment, {
  required String triple,
  required int targetVersion,
}) async {
  Future<String> runXcrun(List<String> arguments) async {
    final ProcessResult result;
    try {
      result = await Process.run('xcrun', arguments);
    } on ProcessException catch (error) {
      throw StateError(
        'ncm_api_enhanced: failed to run xcrun (${error.message}).',
      );
    }
    if (result.exitCode != 0) {
      throw StateError(
        'ncm_api_enhanced: xcrun ${arguments.join(' ')} failed '
        '(${result.exitCode}): ${result.stderr}',
      );
    }
    final value = (result.stdout as String).trim();
    if (value.isEmpty) {
      throw StateError(
        'ncm_api_enhanced: xcrun ${arguments.join(' ')} returned empty output.',
      );
    }
    return value;
  }

  final sdkRoot = await runXcrun(<String>[
    '--sdk',
    'macosx',
    '--show-sdk-path',
  ]);
  final clang = await runXcrun(<String>['--sdk', 'macosx', '--find', 'clang']);
  final clangxx = await runXcrun(<String>[
    '--sdk',
    'macosx',
    '--find',
    'clang++',
  ]);

  final key = triple.replaceAll('-', '_');
  environment['SDKROOT'] = sdkRoot;
  environment['MACOSX_DEPLOYMENT_TARGET'] = '$targetVersion.0';
  environment['CC_$key'] = clang;
  environment['CXX_$key'] = clangxx;
}

void _configureAndroid(
  Map<String, String> environment, {
  required String triple,
  required int apiLevel,
}) {
  final ndk = _findAndroidNdk();
  if (ndk == null) {
    throw StateError(
      'ncm_api_enhanced: Android NDK not found. Set ANDROID_NDK_HOME or '
      'ANDROID_NDK_ROOT, or install an NDK under ANDROID_HOME/ndk.',
    );
  }

  final hostTag = Platform.isMacOS
      ? 'darwin-x86_64'
      : Platform.isWindows
      ? 'windows-x86_64'
      : 'linux-x86_64';
  final toolchainBin = '${ndk.path}/toolchains/llvm/prebuilt/$hostTag/bin';
  final prefix = _androidClangPrefix(triple);
  var clang = File('$toolchainBin/$prefix$apiLevel-clang');
  if (!clang.existsSync()) {
    final candidates =
        Directory(toolchainBin)
            .listSync()
            .whereType<File>()
            .map((file) => file.path)
            .where(
              (path) => path.contains('/$prefix') && path.endsWith('-clang'),
            )
            .toList()
          ..sort();
    if (candidates.isEmpty) {
      throw StateError(
        'ncm_api_enhanced: Android clang for $triple not found in '
        '$toolchainBin',
      );
    }
    clang = File(candidates.first);
  }

  final targetKey = _upperUnderscore(triple);
  final ar = File('$toolchainBin/llvm-ar');
  environment['ANDROID_NDK_HOME'] = ndk.path;
  environment['CARGO_TARGET_${targetKey}_LINKER'] = clang.path;
  environment['CC_${triple.replaceAll('-', '_')}'] = clang.path;
  if (ar.existsSync()) {
    environment['AR_${triple.replaceAll('-', '_')}'] = ar.path;
  }
}

Directory? _findAndroidNdk() {
  final direct = <String?>[
    Platform.environment['ANDROID_NDK_HOME'],
    Platform.environment['ANDROID_NDK_ROOT'],
    Platform.environment['ANDROID_NDK'],
  ];
  for (final path in direct) {
    if (path != null && path.isNotEmpty) {
      final directory = Directory(path);
      if (_hasNdk(directory)) return directory;
    }
  }

  for (final key in <String>['ANDROID_HOME', 'ANDROID_SDK_ROOT']) {
    final sdk = Platform.environment[key];
    if (sdk == null || sdk.isEmpty) continue;
    final ndkRoot = Directory('$sdk/ndk');
    if (!ndkRoot.existsSync()) continue;
    final versions = ndkRoot.listSync().whereType<Directory>().toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    for (final version in versions) {
      if (_hasNdk(version)) return version;
    }
  }
  return null;
}

bool _hasNdk(Directory directory) {
  if (!directory.existsSync()) return false;
  final prebuilt = Directory('${directory.path}/toolchains/llvm/prebuilt');
  return prebuilt.existsSync();
}
