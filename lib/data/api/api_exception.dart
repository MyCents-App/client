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

/// The device could not reach the service at all.
class NetworkException extends ApiException {
  NetworkException(super.message, {super.endpoint});

  @override
  String get userMessage =>
      'Cannot reach MyCents. Check your connection and try again.';
}
