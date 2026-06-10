import 'package:supabase_flutter/supabase_flutter.dart';

class AuthErrorMapper {
  /// Maps raw Supabase AuthException messages to user-friendly messages.
  static String mapAuthException(AuthException e) {
    final message = e.message.toLowerCase();

    if (message.contains('invalid login credentials')) {
      return 'The email or password you entered is incorrect.';
    }
    
    if (message.contains('email not confirmed')) {
      return 'Please check your inbox to verify your account before signing in.';
    }
    
    if (message.contains('user already registered')) {
      return 'An account with this email already exists.';
    }
    
    if (message.contains('password is too short')) {
      return 'Your password must be at least 6 characters long.';
    }

    if (message.contains('network error') || message.contains('failed host lookup')) {
      return 'Network error. Please check your internet connection.';
    }

    if (message.contains('rate limit exceeded')) {
      return 'Too many attempts. Please wait a few minutes and try again.';
    }

    // Default fallback for unknown auth errors
    return 'Authentication failed. Please try again or contact support.';
  }
}
