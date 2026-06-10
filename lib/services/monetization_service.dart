import 'database_service.dart';

enum MonetizationFeature {
  createTracker,
  aiAnalysis,
  customNotification,
  exportData,
}

class MonetizationService {
  static final MonetizationService instance = MonetizationService._init();
  MonetizationService._init();

  // Tier Limits
  static const int maxFreeTrackers = 3;
  static const int maxFreeAnalysesPerMonth = 4;

  bool _isPro = false;
  int _freeAnalysesUsed = 0;

  void updateProStatus(bool isPro, int freeAnalysesUsed) {
    _isPro = isPro;
    _freeAnalysesUsed = freeAnalysesUsed;
  }

  Future<bool> canAccessFeature(MonetizationFeature feature, {Map<String, dynamic>? context}) async {
    if (_isPro) return true;

    switch (feature) {
      case MonetizationFeature.createTracker:
        final currentCount = await trackersCount;
        // Allow if under limit or if current session has a bonus
        return currentCount < (maxFreeTrackers + bonusTrackers);
      
      case MonetizationFeature.aiAnalysis:
        return (_freeAnalysesUsed - bonusAnalyses) < maxFreeAnalysesPerMonth;
      
      case MonetizationFeature.customNotification:
        // Custom notifications might be a pro-only feature
        return false;
      
      case MonetizationFeature.exportData:
        return false;
    }
  }

  // Helper to determine if a paywall should be shown
  bool shouldShowPaywall(MonetizationFeature feature, int currentCount) {
    if (_isPro) return false;
    
    switch (feature) {
      case MonetizationFeature.createTracker:
        return currentCount >= (maxFreeTrackers + bonusTrackers);
      case MonetizationFeature.aiAnalysis:
        return (_freeAnalysesUsed - bonusAnalyses) >= maxFreeAnalysesPerMonth;
      default:
        return true;
    }
  }

  // Reward / Bypass logic
  int bonusTrackers = 0;
  int bonusAnalyses = 0;

  void grantBonusTracker() => bonusTrackers++;
  void grantBonusAnalysis() => bonusAnalyses++;

  // Trackers used
  Future<int> get trackersCount async {
    return await DatabaseService.instance.getTrackersCount();
  }
}
