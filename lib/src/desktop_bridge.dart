import 'bridge.dart';
import 'rust_bridge.dart';

/// Desktop entry point backed by [RustNcmBridge].
///
/// The legacy `bridgeRoot` and `nodeExecutable` arguments are retained for
/// source compatibility and ignored.
class DesktopNcmBridge extends RustNcmBridge {
  DesktopNcmBridge({
    String? bridgeRoot,
    String? nodeExecutable,
    super.callTimeout = kDefaultCallTimeout,
  });
}
