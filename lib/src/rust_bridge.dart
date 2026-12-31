import 'dart:async';
import 'dart:convert';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'bridge.dart';

const String _assetId = 'package:ncm_api_enhanced/native/ncm_api_enhanced.dart';

typedef _NativeCallback = Void Function(Pointer<Utf8>);

@Native<Void Function(Pointer<Utf8>, Pointer<NativeFunction<_NativeCallback>>)>(
  assetId: _assetId,
  symbol: 'ncm_api_call',
)
external void _ncmCall(
  Pointer<Utf8> request,
  Pointer<NativeFunction<_NativeCallback>> callback,
);

@Native<Void Function(Pointer<Utf8>)>(
  assetId: _assetId,
  symbol: 'ncm_api_free_string',
)
external void _ncmFreeString(Pointer<Utf8> ptr);

/// FFI bridge backed by the Rust `ncm-api-rs` crate.
class RustNcmBridge implements NcmBridge {
  RustNcmBridge({Duration callTimeout = kDefaultCallTimeout})
    : _callTimeout = callTimeout;

  final Duration _callTimeout;
  final PendingTable _pending = PendingTable();
  final StreamController<Map<String, dynamic>> _events =
      StreamController<Map<String, dynamic>>.broadcast();
  final Map<int, NativeCallable<_NativeCallback>> _callbacks =
      <int, NativeCallable<_NativeCallback>>{};
  final Map<int, Timer> _timers = <int, Timer>{};

  bool _started = false;
  bool _closed = false;

  @override
  Stream<Map<String, dynamic>> get events => _events.stream;

  @override
  Future<void> start() async {
    if (_closed) {
      throw StateError('start() after shutdown()');
    }
    if (_started) return;
    _started = true;
    if (!_events.isClosed) {
      _events.add(<String, dynamic>{
        'event': 'ready',
        'data': <String, dynamic>{'runtime': 'rust'},
      });
    }
  }

  @override
  Future<void> shutdown() async {
    if (_closed) return;
    _closed = true;
    _started = false;
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    _pending.rejectAll(BridgeError('bridge shut down'));
    if (!_events.isClosed) {
      await _events.close();
    }
  }

  @override
  Future<Map<String, dynamic>> call(
    String method, [
    Map<String, dynamic>? params,
  ]) async {
    if (!_started || _closed) {
      throw StateError('call() before start()');
    }

    final String request;
    try {
      request = jsonEncode(<String, dynamic>{
        'method': method,
        'params': ?params,
      });
    } catch (error, stack) {
      throw BridgeError('failed to encode request', error, stack);
    }

    final entry = _pending.create(method);
    final id = entry.id;
    final completer = entry.completer;

    late final NativeCallable<_NativeCallback> callback;
    callback = NativeCallable<_NativeCallback>.listener((
      Pointer<Utf8> pointer,
    ) {
      _callbacks.remove(id);
      _timers.remove(id)?.cancel();
      final String response;
      try {
        response = pointer.toDartString();
      } finally {
        _ncmFreeString(pointer);
        callback.close();
      }

      final pending = _pending.take(id);
      if (pending == null) return;

      try {
        final decoded = jsonDecode(response);
        if (decoded is! Map) {
          pending.completeError(
            BridgeError('invalid response from Rust bridge'),
          );
          return;
        }
        if (decoded['ok'] == true) {
          final result = decoded['result'];
          if (result is Map) {
            pending.complete(result.cast<String, dynamic>());
          } else {
            pending.completeError(
              BridgeError('invalid result from Rust bridge'),
            );
          }
        } else {
          pending.completeError(
            BridgeError(decoded['error']?.toString() ?? 'unknown error'),
          );
        }
      } catch (error, stack) {
        pending.completeError(
          BridgeError('failed to decode Rust response', error, stack),
        );
      }
    });

    _callbacks[id] = callback;
    _timers[id] = Timer(_callTimeout, () {
      _timers.remove(id);
      final pending = _pending.take(id);
      if (pending != null) {
        pending.completeError(
          TimeoutException(
            'NcmApi.call($method) timed out after '
            '${_callTimeout.inSeconds}s',
          ),
        );
      }
    });

    final requestPointer = request.toNativeUtf8();
    try {
      _ncmCall(requestPointer, callback.nativeFunction);
    } catch (error, stack) {
      _callbacks.remove(id)?.close();
      _timers.remove(id)?.cancel();
      _pending.take(id);
      throw BridgeError('failed to call Rust bridge', error, stack);
    } finally {
      malloc.free(requestPointer);
    }

    return completer.future;
  }
}
