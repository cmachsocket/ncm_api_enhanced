/// ncm_api_enhanced — Flutter FFI bindings for the Rust `ncm-api-rs` crate
/// (unofficial Netease Cloud Music API).
///
/// The Rust cdylib is built by `hook/build.dart` and called through
/// `dart:ffi`. Responses use the upstream shape:
/// `{status, body, cookie}`.
///
/// Concurrency:
///   Every call returns a [Future]. Multiple in-flight calls are dispatched
///   on a shared Tokio runtime in Rust and callbacks are delivered
///   asynchronously to Dart.
///
/// Usage:
/// ```dart
/// import 'package:ncm_api_enhanced/ncm_api_enhanced.dart';
///
/// void main() async {
///   WidgetsFlutterBinding.ensureInitialized();
///   final api = NcmApi();
///   await api.start();
///   final album = await api.call('album', {'id': 12345});
///   print(album['body']);
///   await api.shutdown();
/// }
/// ```
library;

export 'src/ncm_api.dart';
export 'src/bridge.dart' show NcmBridge, BridgeError, kDefaultCallTimeout;
export 'src/desktop_bridge.dart' show DesktopNcmBridge;
export 'src/mobile_bridge.dart' show MobileNcmBridge;
export 'src/platform_bridge.dart' show NcmBridgeFactory;
export 'src/rust_bridge.dart' show RustNcmBridge;
