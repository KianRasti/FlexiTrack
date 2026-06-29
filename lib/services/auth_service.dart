import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:developer' as developer;
import 'local_database_service.dart';
import 'notification_service.dart';
import '../providers/app_state.dart';
import '../services/telemetry_service.dart';

class AuthService {
  static final AuthService instance = AuthService._internal();
  AuthService._internal();

  factory AuthService() => instance;

  final _supabase = Supabase.instance.client;
  bool _isGoogleInitialized = false;

  /// Priority 1: Secure Sign-Out Flow
  /// Thoroughly wipes memory, local storage, and SQLite before re-authenticating anonymously.
  Future<void> signOutUser(AppState appState) async {
    try {
      developer.log('AUTH: Starting secure sign-out...', name: 'AuthService');

      // 1. Wipe Supabase Auth Session
      await _supabase.auth.signOut();

      // 2. Wipe Local Preferences (isPro, tier, etc)
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear(); 
      developer.log('AUTH: Local Preferences cleared.', name: 'AuthService');

      // 3. Wipe Local SQLite Database
      await LocalDatabaseService.instance.wipeDatabase();
      developer.log('AUTH: SQLite Database wiped.', name: 'AuthService');

      // Cancel all scheduled notifications in OS
      await NotificationService().cancelAllNotifications();

      // 4. Reset AppState (In-memory cache)
      appState.resetState();

      // 5. Re-authenticate Anonymously to ensure a valid session for baseline features
      await _supabase.auth.signInAnonymously();
      await TelemetryService().logEvent('anonymous_session_started');
      developer.log('AUTH: New anonymous session created.', name: 'AuthService');

    } catch (e) {
      developer.log('AUTH ERROR during sign-out: $e', name: 'AuthService');
      rethrow;
    }
  }

  /// Priority 4: Update In-App Display Name
  Future<void> updateDisplayName(String name) async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) throw Exception('No authenticated user found.');

      await _supabase.from('profiles').update({
        'full_name': name,
      }).eq('id', user.id);
      
      developer.log('AUTH: Display name updated to $name', name: 'AuthService');
    } catch (e) {
      developer.log('AUTH ERROR updating display name: $e', name: 'AuthService');
      rethrow;
    }
  }

  /// Priority 2: Native Google Sign-In Exchange
  Future<AuthResponse> signInWithGoogle() async {
    try {
      /// Web Client ID registered with Google Cloud.
      const webClientId = '733565067247-c9qncuq18ehad809177ju148j6evl60j.apps.googleusercontent.com';

      /// iOS Client ID (Placeholder for now)
      const iosClientId = 'my-ios-client-id';

      if (!_isGoogleInitialized) {
        await GoogleSignIn.instance.initialize(
          clientId: iosClientId,
          serverClientId: webClientId,
        );
        _isGoogleInitialized = true;
      }

      final googleUser = await GoogleSignIn.instance.authenticate();

      final googleAuth = googleUser.authentication;
      final idToken = googleAuth.idToken;

      // In google_sign_in v7+, accessToken requires an explicit authorization request
      String? accessToken;
      try {
        final authClient = await googleUser.authorizationClient.authorizationForScopes([]);
        accessToken = authClient?.accessToken;
      } catch (_) {
        // Supabase primarily needs the idToken, accessToken is optional
      }

      if (idToken == null) {
        throw 'No ID Token found.';
      }

      final res = await _supabase.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
      );

      // Zombie Account Patch: Enrich profile with Google metadata
      // Trigger already creates the row, we just ensure full_name and username are populated
      // from the Google account if they are missing.
      final user = res.user;
      if (user != null) {
        final emailPrefix = user.email?.split('@').first ?? 'google_user_${DateTime.now().millisecondsSinceEpoch}';
        final displayName = googleUser.displayName ?? emailPrefix;
        
        await _supabase.from('profiles').upsert({
          'id': user.id,
          'full_name': displayName,
          'username': emailPrefix,
          'email': user.email,
        });
        developer.log('AUTH: Profile enriched/created for Google User', name: 'AuthService');
      }

      return res;
    } catch (e) {
      developer.log('AUTH ERROR during Google Sign-In: $e', name: 'AuthService');
      rethrow;
    }
  }
}
