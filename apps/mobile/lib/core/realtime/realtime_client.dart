import 'dart:async';
import 'dart:io';

import 'realtime_event.dart';

abstract interface class RealtimeSocket {
  Stream<dynamic> get stream;
  void add(String message);
  Future<void> close();
}

class DartIoRealtimeSocket implements RealtimeSocket {
  DartIoRealtimeSocket(this._socket);

  final WebSocket _socket;

  @override
  Stream<dynamic> get stream => _socket;

  @override
  void add(String message) {
    _socket.add(message);
  }

  @override
  Future<void> close() {
    return _socket.close();
  }
}

class RealtimeAuthRejectedException implements Exception {
  const RealtimeAuthRejectedException(this.statusCode);

  final int statusCode;

  @override
  String toString() => 'RealtimeAuthRejectedException(statusCode: $statusCode)';
}

typedef RealtimeTokenReader = Future<String?> Function();
typedef RealtimeSocketConnector = Future<RealtimeSocket> Function(
  Uri uri,
  Map<String, dynamic> headers,
);
typedef RealtimeBackoffDelayer = Future<void> Function(Duration delay);
typedef RealtimeAuthRejectedHandler = Future<void> Function();

Uri buildRealtimeWebSocketUri(String baseUrl) {
  final parsed = Uri.parse(baseUrl.trim());
  final scheme = parsed.scheme == 'https' ? 'wss' : 'ws';
  final normalizedPath = parsed.path.replaceAll(RegExp(r'/+$'), '');
  return parsed.replace(
    scheme: scheme,
    path: '$normalizedPath/realtime',
    query: null,
    queryParameters: null,
    fragment: null,
  );
}

Future<RealtimeSocket> defaultRealtimeSocketConnector(
  Uri uri,
  Map<String, dynamic> headers,
) async {
  try {
    final socket = await WebSocket.connect(uri.toString(), headers: headers);
    return DartIoRealtimeSocket(socket);
  } on WebSocketException catch (error) {
    final match = RegExp(r'\b(401|403)\b').firstMatch(error.message);
    if (match != null) {
      throw RealtimeAuthRejectedException(int.parse(match.group(1)!));
    }
    rethrow;
  } on HttpException catch (error) {
    final match = RegExp(r'\b(401|403)\b').firstMatch(error.message);
    if (match != null) {
      throw RealtimeAuthRejectedException(int.parse(match.group(1)!));
    }
    rethrow;
  }
}

class RealtimeClient {
  RealtimeClient({
    required String baseUrl,
    required RealtimeTokenReader tokenReader,
    RealtimeSocketConnector socketConnector = defaultRealtimeSocketConnector,
    RealtimeBackoffDelayer? backoffDelayer,
    RealtimeAuthRejectedHandler? onAuthRejected,
    Duration pingInterval = const Duration(seconds: 45),
    Duration initialBackoff = const Duration(seconds: 1),
    Duration maxBackoff = const Duration(seconds: 30),
  }) : _uri = buildRealtimeWebSocketUri(baseUrl),
       _tokenReader = tokenReader,
       _socketConnector = socketConnector,
       _backoffDelayer = backoffDelayer ?? Future<void>.delayed,
       _onAuthRejected = onAuthRejected,
       _pingInterval = pingInterval,
       _initialBackoff = initialBackoff,
       _maxBackoff = maxBackoff;

  final Uri _uri;
  final RealtimeTokenReader _tokenReader;
  final RealtimeSocketConnector _socketConnector;
  final RealtimeBackoffDelayer _backoffDelayer;
  final RealtimeAuthRejectedHandler? _onAuthRejected;
  final Duration _pingInterval;
  final Duration _initialBackoff;
  final Duration _maxBackoff;

  final StreamController<RealtimeEvent> _eventsController =
      StreamController<RealtimeEvent>.broadcast();

  RealtimeSocket? _socket;
  StreamSubscription<dynamic>? _socketSubscription;
  Timer? _pingTimer;
  bool _shouldReconnect = false;
  bool _isConnecting = false;
  bool _isDisposed = false;
  bool _authRejected = false;
  int _reconnectAttempt = 0;

  Stream<RealtimeEvent> get events => _eventsController.stream;

  Future<void> connect() async {
    if (_isDisposed) {
      return;
    }
    _shouldReconnect = true;
    _authRejected = false;
    await _openConnection();
  }

  Future<void> pause() async {
    _shouldReconnect = false;
    await _closeSocket();
  }

  Future<void> resume() async {
    if (_isDisposed || _authRejected) {
      return;
    }
    _shouldReconnect = true;
    await _openConnection();
  }

  Future<void> disconnect() async {
    _shouldReconnect = false;
    _reconnectAttempt = 0;
    await _closeSocket();
  }

  Future<void> dispose() async {
    _isDisposed = true;
    _shouldReconnect = false;
    await _closeSocket();
    await _eventsController.close();
  }

  Future<void> _openConnection() async {
    if (_isDisposed || _isConnecting || _socket != null || !_shouldReconnect) {
      return;
    }
    _isConnecting = true;
    var shouldRetry = false;
    try {
      final token = await _tokenReader();
      if (token == null || token.trim().isEmpty) {
        _shouldReconnect = false;
        return;
      }
      final socket = await _socketConnector(_uri, {
        'Authorization': 'Bearer ${token.trim()}',
      });
      if (!_shouldReconnect || _isDisposed) {
        await socket.close();
        return;
      }
      _socket = socket;
      _reconnectAttempt = 0;
      _startPingTimer(socket);
      _socketSubscription = socket.stream.listen(
        _handleMessage,
        onError: (_) {
          unawaited(_handleSocketClosed());
        },
        onDone: () {
          unawaited(_handleSocketClosed());
        },
        cancelOnError: true,
      );
    } on RealtimeAuthRejectedException {
      _shouldReconnect = false;
      _authRejected = true;
      final handler = _onAuthRejected;
      if (handler != null) {
        await handler();
      }
    } catch (_) {
      shouldRetry = true;
    } finally {
      _isConnecting = false;
    }
    if (shouldRetry) {
      await _scheduleReconnect();
    }
  }

  void _handleMessage(dynamic data) {
    if (data is! String || _eventsController.isClosed) {
      return;
    }
    final event = RealtimeEvent.tryParse(data);
    if (event != null) {
      _eventsController.add(event);
    }
  }

  Future<void> _handleSocketClosed() async {
    await _closeSocket();
    if (_shouldReconnect && !_isDisposed && !_authRejected) {
      await _scheduleReconnect();
    }
  }

  Future<void> _scheduleReconnect() async {
    if (!_shouldReconnect || _isDisposed || _authRejected || _socket != null) {
      return;
    }
    final shift = _reconnectAttempt.clamp(0, 10);
    final rawMs = _initialBackoff.inMilliseconds * (1 << shift);
    final delayMs = rawMs > _maxBackoff.inMilliseconds
        ? _maxBackoff.inMilliseconds
        : rawMs;
    _reconnectAttempt += 1;
    await _backoffDelayer(Duration(milliseconds: delayMs));
    if (_shouldReconnect && !_isDisposed && !_authRejected) {
      await _openConnection();
    }
  }

  void _startPingTimer(RealtimeSocket socket) {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(_pingInterval, (_) {
      if (_socket == socket) {
        try {
          socket.add('ping');
        } catch (_) {
          unawaited(_handleSocketClosed());
        }
      }
    });
  }

  Future<void> _closeSocket() async {
    _pingTimer?.cancel();
    _pingTimer = null;
    final sub = _socketSubscription;
    _socketSubscription = null;
    await sub?.cancel();
    final socket = _socket;
    _socket = null;
    if (socket != null) {
      await socket.close();
    }
  }
}
