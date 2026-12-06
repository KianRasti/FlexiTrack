import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_app/services/ai_quota_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AiQuotaService.instance.resetBurstTimestampsForTesting();
  });

  group('AiQuotaService Unit Tests', () {
    test('truncateHistory preserves <= 10 turns and trims older turns', () {
      final quotaService = AiQuotaService.instance;
      final history = List.generate(
        15,
        (i) => {'role': i % 2 == 0 ? 'user' : 'model', 'content': 'Message $i'},
      );

      final truncated = quotaService.truncateHistory(history, maxTurns: 10);
      expect(truncated.length, 10);
      expect(truncated.first['content'], 'Message 5');
      expect(truncated.last['content'], 'Message 14');
    });

    test('Layer 1: Burst rate limiter catches rapid message loops (>6/min)', () async {
      final quotaService = AiQuotaService.instance;

      for (int i = 0; i < 6; i++) {
        final check = await quotaService.checkCanSendMessage(isPro: false);
        expect(check.isAllowed, isTrue);
        await quotaService.recordMessageSent(isPro: false);
      }

      final burstCheck = await quotaService.checkCanSendMessage(isPro: false);
      expect(burstCheck.isAllowed, isFalse);
      expect(burstCheck.status, AiQuotaStatus.rateLimitedBurst);
    });

    test('Layer 2: Daily limit reaches cap at 12 messages for Free tier', () async {
      final quotaService = AiQuotaService.instance;
      final prefs = await SharedPreferences.getInstance();
      final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());

      await prefs.setString('ai_daily_usage_date', todayStr);
      await prefs.setInt('ai_daily_usage_count', 12);

      final cappedCheck = await quotaService.checkCanSendMessage(isPro: false);
      expect(cappedCheck.isAllowed, isFalse);
      expect(cappedCheck.status, AiQuotaStatus.dailyLimitReached);
    });

    test('Layer 7: Rewarding ad credits +10 messages to daily quota', () async {
      final quotaService = AiQuotaService.instance;
      final initialSummary = await quotaService.getUsageSummary(isPro: false);
      expect(initialSummary.bonusMessages, 0);

      await quotaService.creditRewardedAdMessages(bonus: 10);
      final updatedSummary = await quotaService.getUsageSummary(isPro: false);
      expect(updatedSummary.bonusMessages, 10);
      expect(updatedSummary.totalDailyLimit, AiQuotaService.freeDailyLimit + 10);
      expect(updatedSummary.adsWatchedToday, 1);
    });
  });
}
