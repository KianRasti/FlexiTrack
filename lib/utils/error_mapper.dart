import 'dart:io';

class ErrorMapper {
  /// Maps raw exceptions (Network, SQLite, Supabase Auth, AI) to user-friendly messages.
  static String map(dynamic e, {String fallback = 'An unexpected error occurred. Please try again.'}) {
    if (e == null) return fallback;
    final message = e.toString().toLowerCase();

    // 1. Network / Socket Connection Failures
    if (message.contains('socketexception') || 
        message.contains('network') || 
        message.contains('failed host lookup') || 
        message.contains('http status 0') || 
        message.contains('connection failed') || 
        message.contains('connection timed out') || 
        message.contains('handshake') ||
        e is SocketException) {
      return 'Network connection lost. Please check your internet connection and try again.';
    }

    // 2. Timeout Exceptions
    if (message.contains('timeout') || message.contains('timed out')) {
      return 'The request timed out. Please try again in a few moments.';
    }

    // 3. SQLite Database Errors
    if (message.contains('sqlite3exception') || 
        message.contains('database') || 
        message.contains('sqlite') ||
        message.contains('sqflite')) {
      return 'Local database error. Your actions have been cached and will resolve automatically.';
    }

    // 4. Session / Auth Expirations
    if (message.contains('auth') || 
        message.contains('unauthorized') || 
        message.contains('jwt') || 
        message.contains('invalid token') ||
        message.contains('session expired')) {
      return 'Your session has expired. Please log out and sign in again to sync your data.';
    }

    // 5. AI / OpenRouter Failures
    if (message.contains('openrouter') || 
        message.contains('ai engine') || 
        message.contains('openai') ||
        message.contains('gpt') ||
        message.contains('gemma') ||
        message.contains('gemini')) {
      return 'The AI engine is temporarily busy. Please try generating your tracker again in a few seconds.';
    }

    // 6. Purchases / Billing Problems
    if (message.contains('purchases') || 
        message.contains('billing') || 
        message.contains('revenuecat') ||
        message.contains('paywall')) {
      return 'Could not retrieve subscription status. Please check your Google Play account.';
    }

    // Strip generic Exception tag if present
    if (e is Exception) {
      final str = e.toString();
      if (str.startsWith('Exception: ')) {
        return str.substring(11);
      }
    }

    return e.toString();
  }
}
