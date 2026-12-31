import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncm_api_enhanced/ncm_api_enhanced.dart';

void main() {
  late RustNcmBridge bridge;

  setUp(() async {
    bridge = RustNcmBridge();
    await bridge.start();
  });

  tearDown(() async {
    await bridge.shutdown();
  });

  test('call() before start() throws a StateError', () async {
    final unstarted = RustNcmBridge();
    await expectLater(
      unstarted.call('inner_version'),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('call() before start()'),
        ),
      ),
    );
  });

  test('shutdown() before start() is idempotent', () async {
    final unstarted = RustNcmBridge();
    await unstarted.shutdown();
    await unstarted.shutdown();
    await expectLater(unstarted.start(), throwsA(isA<StateError>()));
  });

  test('start() emits a ready event', () async {
    final local = RustNcmBridge();
    final ready = Completer<Map<String, dynamic>>();
    final subscription = local.events.listen((event) {
      if (event['event'] == 'ready' && !ready.isCompleted) {
        ready.complete(event);
      }
    });
    await local.start();
    final event = await ready.future.timeout(const Duration(seconds: 2));
    expect(event['data'], <String, dynamic>{'runtime': 'rust'});
    await subscription.cancel();
    await local.shutdown();
  });

  test('inner_version returns the ncm-api-rs version', () async {
    final response = await bridge.call('inner_version');
    expect(response['status'], 200);
    final body = response['body'] as Map<String, dynamic>;
    expect(body['code'], 200);
    expect((body['data'] as Map<String, dynamic>)['version'], isNotEmpty);
    expect(response['cookie'], isA<List<dynamic>>());
  });

  test('params are forwarded to Rust', () async {
    final missing = await bridge.call('eapi_decrypt');
    expect(missing['status'], 400);
    expect((missing['body'] as Map<String, dynamic>)['code'], 400);

    final invalid = await bridge.call('eapi_decrypt', <String, dynamic>{
      'hexString': 'zz',
      'isReq': true,
    });
    expect(invalid['status'], 200);
    expect((invalid['body'] as Map<String, dynamic>)['code'], 200);
  });

  test('unknown method surfaces as BridgeError', () async {
    await expectLater(
      bridge.call('definitely_not_a_method'),
      throwsA(isA<BridgeError>()),
    );
  });

  test('call timeout reports TimeoutException', () async {
    final short = RustNcmBridge(callTimeout: Duration.zero);
    await short.start();
    await expectLater(
      short.call('inner_version'),
      throwsA(isA<TimeoutException>()),
    );
    await short.shutdown();
  });
}
