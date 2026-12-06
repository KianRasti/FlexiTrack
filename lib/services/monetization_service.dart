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
  // NOTE: trackers are UNLIMITED on every tier by product decision. The old
  // maxFreeTrackers cap has been removed and must not be reintroduced.
  static const int maxFreeAnalysesPerMonth = 5;

  bool _isPro = false;

  void updateProStatus(bool isPro, int freeAnalysesUsed) {
    _isPro = isPro;
  }

  Future<bool> canAccessFeature(MonetizationFeature feature, {Map<String, dynamic>? context}) async {
    if (_isPro) return true;

    switch (feature) {
      case MonetizationFeature.createTracker:
        return true;
      
      case MonetizationFeature.aiAnalysis:
        return true;
      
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
        return false;
      case MonetizationFeature.aiAnalysis:
        return false;
      default:
        return true;
    }
  }

  // Reward / Bypass logic
  int bonusTrackers = 0;

  void grantBonusTracker() => bonusTrackers++;

  // Trackers used
  Future<int> get trackersCount async {
    return await DatabaseService.instance.getTrackersCount();
  }
}
