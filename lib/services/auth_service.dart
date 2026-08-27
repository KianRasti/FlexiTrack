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

  /// Permanent Account & Data Deletion
  /// Deletes cloud records (trackers, entries, goals, profile) and local data,
  /// signs out, and resets to a fresh anonymous session.
  Future<void> deleteAccountAndData(AppState appState) async {
    try {
      developer.log('AUTH: Starting permanent account & data deletion...', name: 'AuthService');
      final user = _supabase.auth.currentUser;
      final bool isAnonymous = user?.isAnonymous ?? true;

      // 1. If authenticated user, delete cloud records
      if (user != null && !isAnonymous) {
        try {
          // Fetch user's trackers to cascade-delete dependent records
          final trackersResponse = await _supabase
              .from('trackers')
              .select('id')
              .eq('user_id', user.id);
          final trackerIds = (trackersResponse as List)
              .map((e) => e['id'] as String)
              .toList();

          if (trackerIds.isNotEmpty) {
            try {
              await _supabase.from('entries').delete().inFilter('tracker_id', trackerIds);
            } catch (e) {
              developer.log('AUTH: Note deleting entries: $e', name: 'AuthService');
            }
            try {
              await _supabase.from('tracker_goals').delete().inFilter('tracker_id', trackerIds);
            } catch (e) {
              developer.log('AUTH: Note deleting tracker_goals: $e', name: 'AuthService');
            }
            try {
              await _supabase.from('tracker_achievements').delete().inFilter('tracker_id', trackerIds);
            } catch (e) {
              developer.log('AUTH: Note deleting tracker_achievements: $e', name: 'AuthService');
            }
            try {
              await _supabase.from('trackers').delete().eq('user_id', user.id);
            } catch (e) {
              developer.log('AUTH: Note deleting trackers: $e', name: 'AuthService');
            }
          }

          // Delete user shop purchases
          try {
            await _supabase.from('user_purchases').delete().eq('user_id', user.id);
          } catch (e) {
            developer.log('AUTH: Note deleting user_purchases: $e', name: 'AuthService');
          }

          // Delete profile row
          try {
            await _supabase.from('profiles').delete().eq('id', user.id);
          } catch (e) {
            developer.log('AUTH: Note deleting profiles: $e', name: 'AuthService');
          }
        } catch (e) {
          developer.log('AUTH: Cloud data cleanup exception: $e', name: 'AuthService');
        }
      }

      // 2. Sign out of Supabase
      try {
        await _supabase.auth.signOut();
      } catch (e) {
        developer.log('AUTH: SignOut error: $e', name: 'AuthService');
      }

      // 3. Clear local storage & database
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      await LocalDatabaseService.instance.wipeDatabase();
      await NotificationService().cancelAllNotifications();

      // 4. Reset AppState
      appState.resetState();

      // 5. Re-authenticate anonymously for a fresh clean session
      await _supabase.auth.signInAnonymously();
      await TelemetryService().logEvent('account_deleted_completed');
      developer.log('AUTH: Account deletion complete. Fresh anonymous session active.', name: 'AuthService');

      // 6. Reload baseline categories
      await appState.fetchData();
    } catch (e) {
      developer.log('AUTH ERROR during account deletion: $e', name: 'AuthService');
      rethrow;
    }
  }



  /// Priority 2: Native Google Sign-In Exchange
  Future<AuthResponse> signInWithGoogle() async {
    try {
      /// Web Client ID registered with Google Cloud.
      const webClientId = '224469637369-ugk42odd3cok38opi0sc10g99kri6950.apps.googleusercontent.com';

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
