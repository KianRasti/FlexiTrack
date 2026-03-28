import 'dart:io';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'dart:developer' as developer;

class AdService {
  static final AdService instance = AdService._init();
  AdService._init();

  RewardedAd? _rewardedAd;
  bool _isAdLoaded = false;

  // OFFICIAL GOOGLE TEST AD UNIT IDs
  final String _adUnitId = Platform.isAndroid
      ? 'ca-app-pub-3940256099942544/5224354917'
      : 'ca-app-pub-3940256099942544/1712485313';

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

  void showRewardedAd({required Function onRewardEarned, required Function onFailed}) {
    if (!_isAdLoaded || _rewardedAd == null) {
      developer.log('Ad not ready yet.', name: 'AdMob');
      onFailed();
      // Try to load again for next time
      loadRewardedAd();
      return;
    }

    _rewardedAd!.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _isAdLoaded = false;
        loadRewardedAd(); // Instantly pre-load the next ad
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _isAdLoaded = false;
        loadRewardedAd();
        onFailed();
      },
    );

    _rewardedAd!.show(
      onUserEarnedReward: (AdWithoutView ad, RewardItem reward) {
        onRewardEarned();
      },
    );
  }
}
