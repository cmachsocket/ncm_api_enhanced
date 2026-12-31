import 'bridge.dart';
import 'rust_bridge.dart';

/// Mobile entry point backed by [RustNcmBridge].
class MobileNcmBridge extends RustNcmBridge {
  MobileNcmBridge({super.callTimeout = kDefaultCallTimeout});
}
