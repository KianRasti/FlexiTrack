import 'dart:async';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AiQuotaStatus {
  allowed,
  rateLimitedBurst,
  dailyLimitReached,
  monthlyLimitReached,
  proDailyLimitReached,
}

class AiQuotaCheckResult {
  final AiQuotaStatus status;
  final String? message;
  final Duration? retryAfter;

  const AiQuotaCheckResult({
    required this.status,
    this.message,
    this.retryAfter,
  });

  bool get isAllowed => status == AiQuotaStatus.allowed;
}

class AiUsageSummary {
  final int dailyUsed;
  final int baseDailyLimit;
  final int bonusMessages;
  final int totalDailyLimit;
  final int monthlyUsed;
  final int monthlyLimit;
  final int adsWatchedToday;
  final bool isAdCooldownActive;
  final Duration? adCooldownRemaining;
  final bool isPro;
  final String activeModel;
  final String burstRateLimit;

  const AiUsageSummary({
    required this.dailyUsed,
    required this.baseDailyLimit,
    required this.bonusMessages,
    required this.totalDailyLimit,
    required this.monthlyUsed,
    required this.monthlyLimit,
    required this.adsWatchedToday,
    required this.isAdCooldownActive,
    this.adCooldownRemaining,
    required this.isPro,
    required this.activeModel,
    required this.burstRateLimit,
  });

  int get remainingDailyMessages {
    if (isPro) {
      return (totalDailyLimit - dailyUsed).clamp(0, totalDailyLimit);
    }
    return (totalDailyLimit - dailyUsed).clamp(0, 9999);
  }
}

/// AiQuotaService — Central 8-Layer AI Rate Limiting & Usage Protection Engine
class AiQuotaService {
  static final AiQuotaService instance = AiQuotaService._internal();
  AiQuotaService._internal();

  // Tier Quotas
  static const int freeDailyLimit = 12;
  static const int freeMonthlyLimit = 60;
  static const int proDailyLimit = 200;

  // Rate Limits (Layer 1)
  static const int freeBurstPerMinute = 6;
  static const int proBurstPerMinute = 30;

  // Ad Unlock Config (Layer 7)
  static const int adBonusMessages = 10;
  static const int maxAdsPerDay = 30;
  static const Duration adCooldownDuration = Duration(hours: 1);

  // Ad-free passes (Layer 7b)
  // When a rewarded ad cannot be shown at all (no fill, offline, SDK error) the
  // gated screens used to just proceed anyway - which meant an AdMob fill outage
  // turned into unlimited free AI inference. Allow a small bounded number of
  // passes per day instead, so genuine outages degrade gracefully but cannot be
  // farmed.
  static const int adFreePassesPerDay = 3;

  // Preference Keys
  static const String _keyDailyDate = 'ai_daily_usage_date';
  static const String _keyDailyCount = 'ai_daily_usage_count';
  static const String _keyBonusMessages = 'ai_daily_bonus_messages';
  static const String _keyMonthlyDate = 'ai_monthly_usage_date';
  static const String _keyMonthlyCount = 'ai_monthly_usage_count';
  static const String _keyAdsDate = 'ai_ads_watched_date';
  static const String _keyAdsCount = 'ai_ads_watched_count';
  static const String _keyAdCooldownUntil = 'ai_ad_cooldown_until';
  static const String _keyAdFreePassDate = 'ai_ad_free_pass_date';
  static const String _keyAdFreePassCount = 'ai_ad_free_pass_count';

  // Sliding window timestamps for Layer 1 burst protection
  final List<DateTime> _recentTimestamps = [];

  /// Visible for testing only: clears sliding window burst timestamps
  void resetBurstTimestampsForTesting() {
    _recentTimestamps.clear();
  }

  /// Check whether the user can send an AI message turn right now.
  Future<AiQuotaCheckResult> checkCanSendMessage({required bool isPro}) async {
    final now = DateTime.now();

    // 1. Layer 1: Minute Burst Rate Limit Check
    _cleanupRecentTimestamps(now);
    final maxBurst = isPro ? proBurstPerMinute : freeBurstPerMinute;
    if (_recentTimestamps.length >= maxBurst) {
      final oldest = _recentTimestamps.first;
      final waitDuration = const Duration(minutes: 1) - now.difference(oldest);
      return AiQuotaCheckResult(
        status: AiQuotaStatus.rateLimitedBurst,
        message: 'You are sending messages too quickly. Please wait ${waitDuration.inSeconds.clamp(1, 60)}s.',
        retryAfter: waitDuration,
      );
    }

    final prefs = await SharedPreferences.getInstance();
    await _checkDateResets(prefs, now);

    // 2. Pro Tier Limits (Layer 2 safety soft-cap)
    if (isPro) {
      final dailyUsed = prefs.getInt(_keyDailyCount) ?? 0;
      if (dailyUsed >= proDailyLimit) {
        return const AiQuotaCheckResult(
          status: AiQuotaStatus.proDailyLimitReached,
          message: 'Daily Pro usage limit reached (200 messages). Resets tomorrow at midnight.',
        );
      }
      return const AiQuotaCheckResult(status: AiQuotaStatus.allowed);
    }

    // 3. Free Tier: Monthly Backstop Check (Layer 3, including Ad Bonus credits)
    final monthlyUsed = prefs.getInt(_keyMonthlyCount) ?? 0;
    final bonus = prefs.getInt(_keyBonusMessages) ?? 0;
    if (monthlyUsed >= freeMonthlyLimit + bonus) {
      return const AiQuotaCheckResult(
        status: AiQuotaStatus.monthlyLimitReached,
        message: 'Monthly free AI limit reached (60/60). Watch a short video for +10 turns or upgrade to Pro!',
      );
    }

    // 4. Free Tier: Daily Ceiling Check (Layer 2 with Ad Bonus credits)
    final dailyUsed = prefs.getInt(_keyDailyCount) ?? 0;
    final totalDailyAllowed = freeDailyLimit + bonus;

    if (dailyUsed >= totalDailyAllowed) {
      return const AiQuotaCheckResult(
        status: AiQuotaStatus.dailyLimitReached,
        message: 'Daily message limit reached (12/12). Watch a short video for +10 messages or upgrade to Pro!',
      );
    }

    return const AiQuotaCheckResult(status: AiQuotaStatus.allowed);
  }

  /// Record a message sent successfully and increment usage counters.
  Future<void> recordMessageSent({required bool isPro}) async {
    final now = DateTime.now();
    _cleanupRecentTimestamps(now);
    _recentTimestamps.add(now);

    final prefs = await SharedPreferences.getInstance();
    await _checkDateResets(prefs, now);

    final dailyUsed = (prefs.getInt(_keyDailyCount) ?? 0) + 1;
    final monthlyUsed = (prefs.getInt(_keyMonthlyCount) ?? 0) + 1;

    await prefs.setInt(_keyDailyCount, dailyUsed);
    await prefs.setInt(_keyMonthlyCount, monthlyUsed);
  }

  /// Truncate conversation history to the last [maxTurns] turns (Layer 4).
  /// Preserves input token budget by ~45% while maintaining recent context.
  List<Map<String, dynamic>> truncateHistory(
    List<Map<String, dynamic>> history, {
    int maxTurns = 10,
  }) {
    if (history.length <= maxTurns) {
      return history;
    }
    return history.sublist(history.length - maxTurns);
  }

  /// Checks if the user is eligible to watch a rewarded ad for bonus turns.
  Future<bool> canWatchRewardAd() async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    await _checkDateResets(prefs, now);

    final cooldownUntil = prefs.getInt(_keyAdCooldownUntil) ?? 0;
    if (cooldownUntil > now.millisecondsSinceEpoch) {
      return false;
    }

    final adsWatched = prefs.getInt(_keyAdsCount) ?? 0;
    return adsWatched < maxAdsPerDay;
  }

  /// Consume one "no ad was available" pass. Returns false once the daily
  /// allowance is used up, so a fill outage cannot be farmed indefinitely.
  Future<bool> tryConsumeAdFreePass() async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    await _checkDateResets(prefs, now);
    final used = prefs.getInt(_keyAdFreePassCount) ?? 0;
    if (used >= adFreePassesPerDay) return false;
    await prefs.setInt(_keyAdFreePassCount, used + 1);
    return true;
  }

  /// Credits +10 messages after a completed rewarded video ad (Layer 7).
  Future<void> creditRewardedAdMessages({int bonus = adBonusMessages}) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    await _checkDateResets(prefs, now);

    final currentBonus = prefs.getInt(_keyBonusMessages) ?? 0;
    await prefs.setInt(_keyBonusMessages, currentBonus + bonus);

    final adsWatched = (prefs.getInt(_keyAdsCount) ?? 0) + 1;
    await prefs.setInt(_keyAdsCount, adsWatched);

    if (adsWatched >= maxAdsPerDay) {
      final cooldownEnd = now.add(adCooldownDuration).millisecondsSinceEpoch;
      await prefs.setInt(_keyAdCooldownUntil, cooldownEnd);
    }
  }

  /// Retrieves a comprehensive summary of current quotas and usage for the Settings Hub UI.
  Future<AiUsageSummary> getUsageSummary({required bool isPro}) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    await _checkDateResets(prefs, now);

    final dailyUsed = prefs.getInt(_keyDailyCount) ?? 0;
    final bonus = prefs.getInt(_keyBonusMessages) ?? 0;
    final monthlyUsed = prefs.getInt(_keyMonthlyCount) ?? 0;
    final adsWatched = prefs.getInt(_keyAdsCount) ?? 0;
    final cooldownUntil = prefs.getInt(_keyAdCooldownUntil) ?? 0;

    final isCooldown = cooldownUntil > now.millisecondsSinceEpoch;
    final Duration? cooldownRemaining = isCooldown
        ? Duration(milliseconds: cooldownUntil - now.millisecondsSinceEpoch)
        : null;

    final baseLimit = isPro ? proDailyLimit : freeDailyLimit;
    final totalDaily = isPro ? proDailyLimit : (freeDailyLimit + bonus);

    return AiUsageSummary(
      dailyUsed: dailyUsed,
      baseDailyLimit: baseLimit,
      bonusMessages: bonus,
      totalDailyLimit: totalDaily,
      monthlyUsed: monthlyUsed,
      monthlyLimit: isPro ? 9999 : freeMonthlyLimit,
      adsWatchedToday: adsWatched,
      isAdCooldownActive: isCooldown,
      adCooldownRemaining: cooldownRemaining,
      isPro: isPro,
      activeModel: 'gemini-4-hydrogen',
      burstRateLimit: isPro ? '30 msgs/min (Pro)' : '6 msgs/min (Free)',
    );
  }

  void _cleanupRecentTimestamps(DateTime now) {
    const window = Duration(minutes: 1);
    _recentTimestamps.removeWhere((ts) => now.difference(ts) > window);
  }

  Future<void> _checkDateResets(SharedPreferences prefs, DateTime now) async {
    final todayStr = DateFormat('yyyy-MM-dd').format(now);
    final monthStr = DateFormat('yyyy-MM').format(now);

    // Reset daily counters on new calendar day
    final savedDailyDate = prefs.getString(_keyDailyDate);
    if (savedDailyDate != todayStr) {
      await prefs.setString(_keyDailyDate, todayStr);
      await prefs.setInt(_keyDailyCount, 0);
      await prefs.setInt(_keyBonusMessages, 0);
    }

    // Reset ads count if new day
    final savedAdsDate = prefs.getString(_keyAdsDate);
    if (savedAdsDate != todayStr) {
      await prefs.setString(_keyAdsDate, todayStr);
      await prefs.setInt(_keyAdsCount, 0);
      await prefs.remove(_keyAdCooldownUntil);
    }

    // Reset the no-ad-available pass allowance on a new day
    final savedPassDate = prefs.getString(_keyAdFreePassDate);
    if (savedPassDate != todayStr) {
      await prefs.setString(_keyAdFreePassDate, todayStr);
      await prefs.setInt(_keyAdFreePassCount, 0);
    }

    // Reset monthly counters on new month
    final savedMonthlyDate = prefs.getString(_keyMonthlyDate);
    if (savedMonthlyDate != monthStr) {
      await prefs.setString(_keyMonthlyDate, monthStr);
      await prefs.setInt(_keyMonthlyCount, 0);
    }
  }
}
