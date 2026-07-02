import 'dart:io';
import 'dart:async';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'dart:developer' as developer;

class AdService {
  static final AdService instance = AdService._init();
  AdService._init();

  RewardedAd? _rewardedAd;
  bool _isAdLoaded = false;

  // PRODUCTION GOOGLE ADMOB AD UNIT IDs
  final String _adUnitId = Platform.isAndroid
      ? 'ca-app-pub-9222313122087860/3046991463'
      : 'ca-app-pub-9222313122087860/2474359327';

  void loadRewardedAd() {
    RewardedAd.load(
      adUnitId: _adUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          developer.log('Rewarded Ad loaded successfully', name: 'AdMob');
          _rewardedAd = ad;
          _isAdLoaded = true;
        },
        onAdFailedToLoad: (error) {
          developer.log('Rewarded Ad failed to load: $error', name: 'AdMob');
          _rewardedAd = null;
          _isAdLoaded = false;
        },
      ),
    );
  }

  Future<bool> showRewardedAd({
    required Function onRewardEarned,
    required Function onFailed,
  }) async {
    if (!_isAdLoaded || _rewardedAd == null) {
      developer.log('Ad not ready yet.', name: 'AdMob');
      onFailed();
      loadRewardedAd();
      return false;
    }

    final completer = Completer<bool>();

    _rewardedAd!.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _isAdLoaded = false;
        loadRewardedAd();
        if (!completer.isCompleted) completer.complete(false);
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _isAdLoaded = false;
        loadRewardedAd();
        onFailed();
        if (!completer.isCompleted) completer.complete(false);
      },
    );

    _rewardedAd!.show(
      onUserEarnedReward: (AdWithoutView ad, RewardItem reward) {
        onRewardEarned();
        if (!completer.isCompleted) completer.complete(true);
      },
    );

    return completer.future;
  }
}
