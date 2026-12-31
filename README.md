# ncm_api_enhanced

Flutter FFI wrapper around [`ncm-api-rs`](https://crates.io/crates/ncm-api-rs), a Rust NetEase Cloud Music API SDK.

The package exposes the usable methods of `ncm-api-rs` (384 of 386; binary upload methods are excluded) through `NcmApi.call` and runtime `noSuchMethod` dispatch. No Node.js runtime is required.

```dart
final api = NcmApi();
await api.start();

final album = await api.call('album', {'id': 12345});
print(album['body']);

await api.shutdown();
```

## Platforms

| Platform | Native asset |
| --- | --- |
| Linux | `libncm_api_enhanced_ffi.so` |
| macOS | `libncm_api_enhanced_ffi.dylib` |
| Windows | `ncm_api_enhanced_ffi.dll` |
| Android | `libncm_api_enhanced_ffi.so` |
| iOS | `libncm_api_enhanced_ffi.dylib` |

`hook/build.dart` compiles the Rust crate under `rust/` with Cargo in release mode and registers the resulting cdylib as the `native/ncm_api_enhanced.dart` code asset. `RustNcmBridge` calls it through `dart:ffi`; responses arrive asynchronously through a `NativeCallable.listener`.

## Requirements

- Flutter with Dart native assets enabled.
- A Rust toolchain with the target for the platform being built.
- Android additionally needs the NDK and the Rust target, for example:
  `rustup target add aarch64-linux-android`.
- iOS additionally needs the Rust target and Xcode, for example:
  `rustup target add aarch64-apple-ios`.

Set `ANDROID_NDK_HOME` or `ANDROID_NDK_ROOT` (or install an NDK under `ANDROID_HOME/ndk`) for Android builds. Set `CARGO` to use a Cargo binary other than the one on `PATH`.

## Install

```yaml
dependencies:
  ncm_api_enhanced:
    path: ../ncm_api_enhanced
```

For the local sibling checkout used by Oceanus, or use the published package version once released.

## Usage

```dart
final banner = await api.call('banner');
final me = await api.call('user_account');
final qr = await api.call('login_qr_create', {'type': 1});
final key = qr['body']['data']['qrcode'] as String;
final check = await api.call('login_qr_check', {'key': key, 'qrimg': true});
```

Method names are snake_case (`album`, `search`, `song_url_v1`, `login_cellphone`). `api.call` validates the name against the supported method set and throws `ArgumentError` synchronously for unsupported names.

Parameters are the same query fields accepted by the NetEase HTTP API. Values are converted to strings before being passed to Rust; `null` parameters are omitted. A `cookie` value may be a `String` (`'MUSIC_U=...; __csrf=...'`) or a `Map<String, String>`.

### Concurrency

Calls run concurrently on a shared Tokio runtime. Each request has its own callback and reply id, so multiple pending calls do not block each other.

### Error semantics

| What | What you get |
| --- | --- |
| Unknown method | `ArgumentError` from `NcmApi.call` |
| Upstream business error (`body.code != 200`) | Resolved map `{status: 200, body: ..., cookie: [...]}` so callers inspect `body.code` |
| Timeout (`kDefaultCallTimeout = 30s`) | `TimeoutException` |
| Bridge/FFI/network failure | `BridgeError` |

## Architecture

```text
Flutter app
  └─ NcmApi.call(method, params)
      └─ RustNcmBridge                dart:ffi / NativeCallable.listener
          └─ libncm_api_enhanced_ffi   ncm_api_enhanced_ffi crate (rust/)
              └─ ncm-api-rs           reqwest + Tokio → music.163.com
```

`rust/src/dispatch.rs` maps method names to `ncm-api-rs` client methods. The FFI boundary passes JSON `{method, params}` and receives JSON `{ok, result}` or `{ok, error}`.

`NcmApi` also supports dynamic dispatch such as `api.album({'id': 12345})` through `noSuchMethod`, but the Dart analyzer cannot see those methods. Prefer `api.call`.

## Tests

```sh
flutter pub get
flutter test --exclude-tags=hook
flutter test --tags=hook
```

Live smoke tests require network access:

```sh
NCM_LIVE_TEST=1 flutter test test/bridge_smoke_test.dart test/readme_verify_test.dart
```

Rust wrapper checks:

```sh
cd rust
cargo fmt --check
cargo clippy --all-targets -- -D warnings
cargo test
```

## Updating `ncm-api-rs`

Update the version in `rust/Cargo.toml`, refresh `rust/Cargo.lock` with `cargo update -p ncm-api-rs`, and regenerate `rust/src/dispatch.rs` if the crate adds or removes API methods. Keep the Weapi override for `song_url_v1` in `rust/src/lib.rs` unless the upstream crate supports selecting the crypto mode per request.

## License

MIT.
