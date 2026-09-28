/// A failed call to the backend or the engine.
///
/// Carries the HTTP status so callers can distinguish the cases the UI must
/// actually handle — 401 (re-authenticate), 409 (the receipt still has items
/// needing a category), 413 (receipt too long for the model) — from generic
/// failure.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.endpoint});

  final String message;
  final int? statusCode;
  final String? endpoint;

  bool get isUnauthorized => statusCode == 401;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;
  bool get isTooLarge => statusCode == 413;
  bool get isUnavailable => statusCode == 503;

  /// Something the user could plausibly act on, rather than a stack trace.
  String get userMessage {
    if (statusCode == null) return message;
    switch (statusCode!) {
      case 401:
        return 'Your session expired. Please sign in again.';
      case 413:
        return message; // the engine explains the page/token limit itself
      case 502:
      case 503:
        return 'The service is busy or starting up. Try again in a moment.';
      case 504:
        return 'That took too long. Try again with a clearer photo.';
      default:
        return message;
    }
  }

  @override
  String toString() =>
      'ApiException(${statusCode ?? "-"}${endpoint == null ? "" : " $endpoint"}): $message';
}

/// The photo reached the engine, was read, and is not a receipt.
///
/// A separate class because the UI response is different in kind: there is
/// nothing to retry — the same photo will be rejected again — so the screen
/// must ask for a NEW photo rather than offering "Try again".
///
/// The engine decides this from the OCR text before it calls the model,
/// because the model cannot be trusted to refuse: given a menu with no
/// prices on it, it invented an amount for every dish and returned a
/// confident total. A user would have banked an expense they never made.
class NotAReceiptException extends ApiException {
  NotAReceiptException(super.message, {super.endpoint}) : super(statusCode: 422);

  @override
  String get userMessage => message;
}

/// The device could not reach the service at all.
class NetworkException extends ApiException {
  NetworkException(super.message, {super.endpoint});

  @override
  String get userMessage =>
      'Cannot reach MyCents. Check your connection and try again.';
}

/// The extraction engine could not be reached, or answered as something other
/// than the engine.
///
/// Deliberately worded away from the user's own connection. The engine runs on
/// a GPU workstation behind a tunnel that is regularly off, and the generic
/// message sent a user checking their wifi for half an hour while the tunnel
/// was simply down — everything else in the app kept working throughout,
/// because only scanning depends on it.
class EngineUnreachableException extends ApiException {
  EngineUnreachableException(super.message, {super.endpoint, super.statusCode});

  @override
  String get userMessage =>
      'The receipt scanner is offline right now. Everything else still '
      'works — you can add this expense by hand, or try scanning again '
      'later.';
}
