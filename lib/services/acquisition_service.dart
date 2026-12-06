import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:play_install_referrer/play_install_referrer.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'dart:developer' as developer;

/// Result returned when applying an in-app creator / referral code.
class ReferralCodeResult {
  final bool ok;
  final String? affiliateCode;
  final String? errorCode;
  final String message;

  const ReferralCodeResult({
    required this.ok,
    this.affiliateCode,
    this.errorCode,
    required this.message,
  });
}

/// AcquisitionService — free first-touch install attribution.
///
/// Sourced entirely from Google-owned infrastructure:
///   * Google Play Install Referrer API (free, no third-party SDK)
///   * the Supabase project the app already talks to
///
/// How it works
///   1. Every creator gets a tracked link:
///        https://play.google.com/store/apps/details?id=com.kitech.flexitrack
///          &referrer=utm_source%3Dcreator_ahmet%26utm_medium%3Dtiktok
///   2. Google Play stores that `referrer` string against the install and hands
///      it back on first launch via [PlayInstallReferrer].
///   3. We parse it and write one append-only row to `acquisition_attribution`
///      (see supabase/migrations/012_acquisition_attribution.sql).
///
/// Why it listens to auth state instead of being called at sign-up
///   The app creates an ANONYMOUS Supabase user before the user ever signs up.
///   Signing up later produces a DIFFERENT auth user id. By subscribing to
///   [GoTrueClient.onAuthStateChange] once at startup we automatically stamp the
///   referrer onto every user id the install ever gets — covering anonymous
///   installs, email sign-ups, Google sign-ins and post-sign-out sessions with a
///   single hook and no edits to the auth flows.
///
/// The row is INSERT-only (`ignoreDuplicates`); first touch is never overwritten.
class AcquisitionService {
  AcquisitionService._internal();
  static final AcquisitionService _instance = AcquisitionService._internal();
  factory AcquisitionService() => _instance;

  /// Persisted random fallback id, used only when Play returns no timestamps.
  static const String _kFallbackInstallId = 'ft_acq_install_id';

  /// Persisted creator referral code so it survives restarts & auth upgrades.
  static const String _kReferralCode = 'ft_acq_referral_code';

  static const String _table = 'acquisition_attribution';

  /// Base Play Store listing URL (no trailing slash).
  static const String playStoreBase =
      'https://play.google.com/store/apps/details?id=com.kitech.flexitrack';

  final GoTrueClient _auth = Supabase.instance.client.auth;
  final SupabaseClient _db = Supabase.instance.client;

  StreamSubscription<AuthState>? _authSub;
  bool _initialized = false;

  String? _installId;
  String? _rawReferrer;
  String? _source;
  String? _medium;
  String? _campaign;
  String? _content;
  bool _isOrganic = true;
  int? _clickTs;
  int? _beginTs;

  bool _captureComplete = false;

  /// Stable per-install id: `<referrer_click_ts>-<install_begin_ts>` from Play,
  /// else a persisted random UUID. Survives the anonymous -> registered account
  /// migration, so it is the correct key for counting unique installs.
  String? get installId => _installId;

  /// Parsed `utm_source` — the creator/campaign key. Null for organic installs.
  String? get source => _source;
  bool get isOrganic => _isOrganic;
  String? get rawReferrer => _rawReferrer;

  /// Build a tracked Play Store link for a creator/campaign.
  ///
  /// The returned URL must be opened on the Android device; the referrer only
  /// reaches the app when the install originates from this Play Store listing.
  static String buildTrackedLink({
    required String source,
    String? medium,
    String? campaign,
    String? content,
  }) {
    final params = <String, String>{'utm_source': source};
    if (medium != null && medium.isNotEmpty) params['utm_medium'] = medium;
    if (campaign != null && campaign.isNotEmpty) params['utm_campaign'] = campaign;
    if (content != null && content.isNotEmpty) params['utm_content'] = content;

    // Canonical Google form: the whole referrer value is percent-encoded, so the
    // inner '=' and '&' become %3D / %26. Play decodes it back to a plain query
    // string before handing it to the Install Referrer API.
    final query = params.entries.map((e) => '${e.key}=${e.value}').join('&');
    return '$playStoreBase&referrer=${Uri.encodeComponent(query)}';
  }

  /// Call once from the app root (see `MainLayout.initState`). Idempotent.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    await _captureInstallReferrer();

    // Every future auth transition gets stamped with this install's referrer.
    _authSub = _auth.onAuthStateChange.listen((state) {
      final uid = state.session?.user.id;
      if (uid != null && _captureComplete) unawaited(_record(uid));
    });

    // And the session that already exists at boot.
    final uid = _auth.currentUser?.id;
    if (uid != null) unawaited(_record(uid));
  }

  /// Releases the auth listener. Not normally needed — the service lives for the
  /// lifetime of the process.
  void dispose() {
    _authSub?.cancel();
    _authSub = null;
    _initialized = false;
  }

  Future<void> _captureInstallReferrer() async {
    // The Install Referrer API is Play-only; anything else is organic by default.
    if (kIsWeb || !Platform.isAndroid) {
      _installId = await _fallbackInstallId();
      await _restoreSavedReferralCodeIfOrganic();
      _captureComplete = true;
      developer.log('Acquisition: non-Android platform, organic only.',
          name: 'Acquisition');
      return;
    }

    try {
      final details = await PlayInstallReferrer.installReferrer;

      _rawReferrer = details.installReferrer;
      _clickTs = details.referrerClickTimestampServerSeconds;
      _beginTs = details.installBeginTimestampServerSeconds;

      final raw = _rawReferrer?.trim() ?? '';
      if (raw.isNotEmpty) {
        // Play hands back a raw query string: utm_source=x&utm_medium=y
        // A leading '?' is tolerated either way.
        final query = Uri.splitQueryString(
          raw.startsWith('?') ? raw.substring(1) : raw,
        );
        final src = _nonEmpty(query['utm_source'])?.toLowerCase();
        final med = _nonEmpty(query['utm_medium'])?.toLowerCase();

        // Google Play auto-appends `utm_source=google-play&utm_medium=organic`
        // to installs that arrive organically from the Play Store. That is NOT a
        // campaign. Treating it as one attributes every organic install to a
        // phantom source called "google-play" and corrupts campaign reporting.
        final isPlayOrganic = med == 'organic' ||
            (src == 'google-play' && med == null);

        if (isPlayOrganic) {
          _source = null;
          _medium = null;
          _campaign = null;
          _content = null;
          _isOrganic = true;
        } else {
          _source = src;
          _medium = med;
          _campaign = _nonEmpty(query['utm_campaign']);
          _content = _nonEmpty(query['utm_content']);
          _isOrganic = src == null;
        }
      }

      developer.log(
        'Acquisition: referrer="${_rawReferrer ?? ''}" source=${_source ?? '(organic)'}',
        name: 'Acquisition',
      );
    } catch (e) {
      // No Play Services, a sideloaded build, or a first run with no referrer.
      // Not an error worth surfacing — the install is simply organic/unknown.
      developer.log('Acquisition: referrer unavailable ($e)', name: 'Acquisition');
    }

    _installId = await _resolveInstallId();
    await _restoreSavedReferralCodeIfOrganic();
    _captureComplete = true;
  }

  Future<void> _restoreSavedReferralCodeIfOrganic() async {
    if (!_isOrganic) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = _nonEmpty(prefs.getString(_kReferralCode))?.toLowerCase();
      if (saved != null) {
        _source = saved;
        _medium = 'referral_code';
        _isOrganic = false;
      }
    } catch (_) {
      // Non-fatal
    }
  }

  /// Returns the currently attributed creator code (or null if organic/none).
  Future<String?> fetchCurrentAttributionSource() async {
    if (!_isOrganic &&
        _source != null &&
        _source!.isNotEmpty &&
        _source != 'google-play') {
      return _source;
    }

    final uid = _auth.currentUser?.id;
    if (uid == null) return null;

    try {
      final row = await _db
          .from(_table)
          .select('source, is_organic')
          .eq('user_id', uid)
          .maybeSingle();

      if (row != null && row['is_organic'] == false) {
        final src = _nonEmpty(row['source'] as String?)?.toLowerCase();
        if (src != null && src != 'google-play') {
          _source = src;
          _isOrganic = false;
          return src;
        }
      }
    } catch (e) {
      developer.log('Acquisition: fetchCurrentAttributionSource failed: $e',
          name: 'Acquisition');
    }
    return null;
  }

  /// Validates and applies a creator / referral code via the Supabase RPC.
  Future<ReferralCodeResult> applyReferralCode(String rawCode) async {
    final code = rawCode.trim().toLowerCase();
    if (code.length < 2) {
      return const ReferralCodeResult(
        ok: false,
        errorCode: 'invalid_or_inactive_code',
        message: 'Please enter a valid creator code.',
      );
    }

    if (_auth.currentUser == null) {
      return const ReferralCodeResult(
        ok: false,
        errorCode: 'not_authenticated',
        message: 'Please sign in or wait a moment and try again.',
      );
    }

    try {
      final dynamic rawResp = await _db.rpc(
        'apply_referral_code',
        params: {'p_code': code},
      );

      final Map<String, dynamic> resp = rawResp is Map
          ? Map<String, dynamic>.from(rawResp)
          : <String, dynamic>{};

      if (resp['ok'] == true) {
        final applied =
            _nonEmpty(resp['affiliate_code'] as String?)?.toLowerCase() ?? code;
        _source = applied;
        _medium = 'referral_code';
        _isOrganic = false;
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_kReferralCode, applied);
        } catch (_) {}

        return ReferralCodeResult(
          ok: true,
          affiliateCode: applied,
          message:
              'Creator code "${applied.toUpperCase()}" applied! Thank you for supporting them.',
        );
      }

      final errCode = resp['error'] as String?;
      if (errCode == 'already_attributed') {
        final existing =
            _nonEmpty(resp['existing_source'] as String?)?.toLowerCase();
        if (existing != null) {
          _source = existing;
          _isOrganic = false;
        }
      }

      final String message;
      switch (errCode) {
        case 'invalid_or_inactive_code':
          message = 'That creator code is invalid or no longer active.';
          break;
        case 'already_subscribed':
          message = 'Creator codes can only be applied before subscribing to Pro.';
          break;
        case 'already_attributed':
          message = 'A creator code is already linked to your account.';
          break;
        case 'not_authenticated':
          message = 'Please sign in and try again.';
          break;
        default:
          message = 'Could not apply creator code. Please try again.';
      }

      return ReferralCodeResult(
        ok: false,
        errorCode: errCode,
        message: message,
      );
    } catch (e) {
      developer.log('Acquisition: applyReferralCode failed: $e',
          name: 'Acquisition');
      return const ReferralCodeResult(
        ok: false,
        errorCode: 'network_error',
        message: 'Connection error while applying code. Please try again.',
      );
    }
  }

  /// Prefers a Play-derived deterministic id so the value survives a
  /// SharedPreferences wipe on sign-out (see AuthService.signOutUser).
  Future<String> _resolveInstallId() async {
    final click = _clickTs;
    final begin = _beginTs;
    if (click != null && begin != null && begin > 0) {
      return 'play-$click-$begin';
    }
    return _fallbackInstallId();
  }

  Future<String> _fallbackInstallId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_kFallbackInstallId);
    if (existing != null && existing.isNotEmpty) return existing;

    final generated = 'gen-${const Uuid().v4()}';
    await prefs.setString(_kFallbackInstallId, generated);
    return generated;
  }

  /// Writes this install's attribution against [userId]. INSERT-only: an existing
  /// row for that user is left untouched, preserving first touch.
  Future<void> _record(String userId) async {
    final installId = _installId;
    if (installId == null) return;

    String appVersion = 'unknown';
    try {
      final info = await PackageInfo.fromPlatform();
      appVersion = '${info.version}+${info.buildNumber}';
    } catch (_) {
      // Non-fatal — attribution matters more than the version stamp.
    }

    try {
      await _db.from(_table).upsert(
        {
          'user_id': userId,
          'install_id': installId,
          'source': _source,
          'medium': _medium,
          'campaign': _campaign,
          'content': _content,
          'raw_referrer': _rawReferrer,
          'is_organic': _isOrganic,
          'referrer_click_ts': _clickTs,
          'install_begin_ts': _beginTs,
          'is_anonymous': _auth.currentUser?.isAnonymous,
          'platform': Platform.operatingSystem,
          'app_version': appVersion,
        },
        onConflict: 'user_id',
        ignoreDuplicates: true,
      );
      developer.log('Acquisition: recorded source=${_source ?? '(organic)'}',
          name: 'Acquisition');
    } catch (e) {
      // Never let marketing plumbing break the app.
      developer.log('Acquisition: record failed: $e', name: 'Acquisition');
    }
  }

  static String? _nonEmpty(String? v) {
    final t = v?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }
}
