import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../providers/app_state.dart';
import '../utils/theme.dart';
import '../widgets/feedback_modal.dart';
import 'settings_screen.dart';
import 'login_screen.dart';
import '../services/purchases_service.dart';
import '../services/monetization_service.dart';
import '../services/auth_service.dart';
import '../services/telemetry_service.dart';
import '../models/user_profile.dart';
import '../models/shop_item.dart';
import '../services/shop_service.dart';
import 'package:dice_bear/dice_bear.dart';
import '../utils/avatar_assets.dart';
import 'package:intl/intl.dart';
import '../utils/error_mapper.dart';
import '../widgets/flexi_error_ui.dart';
import '../widgets/sakura_background.dart';
import '../widgets/custom_avatar_renderer.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _isEditing = false;
  late TextEditingController _displayNameController;
  late String _currentAvatar;
  late ImagePicker _picker;

  String _activeCategory = 'Hair & Hats'; 
  String _shopFilter = 'all'; // 'all', 'owned', 'shop', 'pro'
  Map<String, String> _avatarState = {
    'seed': 'default',
    'skinColor': 'edb98a',
    'hairColor': '2c1b18',
    'facialHairColor': '2c1b18',
    'hatColor': '262e33',
    'clothingColor': '65c9ff',
    'accessoriesColor': '262e33',
    'top': 'shortFlat',
    'clothing': 'hoodie',
    'accessories': 'blank',
    'eyes': 'default',
    'eyebrows': 'default',
    'mouth': 'default',
    'facialHair': 'blank',
  };

  @override
  void initState() {
    super.initState();
    final appState = Provider.of<AppState>(context, listen: false);
    final userProfile = appState.profile;
    _displayNameController = TextEditingController(
      text: userProfile?.displayName ?? appState.getDisplayName(),
    );
    _currentAvatar = appState.userAvatar;
    _picker = ImagePicker();

    // Load existing state or initialize with random seed
    if (appState.profile?.avatarState != null && appState.profile!.avatarState!.isNotEmpty) {
      _avatarState.addAll(Map<String, String>.from(appState.profile!.avatarState!));
      
      // Sanitize legacy invalid values
      if (_avatarState['top'] == 'winterHat01') {
        _avatarState['top'] = 'winterHat1';
      }
    } else {
      // Random Initialization for new users
      _avatarState['seed'] = DateTime.now().millisecondsSinceEpoch.toString();
    }

    // Refresh server shop catalog when Profile screen opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        appState.fetchShopCatalog();
      }
    });
  }

  String _sanitizeVariant(String category, String? value) {
    if (value == null || value == 'blank') return 'blank';
    switch (category) {
      case 'accessories':
        const allowed = {'eyepatch', 'kurt', 'prescription01', 'prescription02', 'round', 'sunglasses', 'wayfarers'};
        return allowed.contains(value) ? value : 'blank';
      case 'top':
        const allowed = {'shortFlat', 'shaggyMullet', 'bigHair', 'bob', 'bun', 'curly', 'curvy', 'dreads', 'dreads01', 'dreads02', 'frida', 'frizzle', 'fro', 'froBand', 'hat', 'hijab', 'longButNotTooLong', 'miaWallace', 'shaggy', 'shavedSides', 'shortCurly', 'shortRound', 'shortWaved', 'sides', 'straight01', 'straight02', 'straightAndStrand', 'theCaesar', 'theCaesarAndSidePart', 'turban', 'winterHat1', 'winterHat02', 'winterHat03', 'winterHat04'};
        return allowed.contains(value) ? value : 'shortFlat';
      case 'clothing':
        const allowed = {'hoodie', 'blazerAndShirt', 'blazerAndSweater', 'collarAndSweater', 'graphicShirt', 'overall', 'shirtCrewNeck', 'shirtScoopNeck', 'shirtVNeck'};
        return allowed.contains(value) ? value : 'shirtCrewNeck';
      case 'facialHair':
        const allowed = {'beardLight', 'beardMajestic', 'beardMedium', 'moustacheFancy', 'moustacheMagnum'};
        return allowed.contains(value) ? value : 'blank';
      case 'eyes':
        const allowed = {'default', 'closed', 'cry', 'eyeRoll', 'happy', 'hearts', 'side', 'squint', 'surprised', 'wink', 'winkWacky', 'xDizzy'};
        return allowed.contains(value) ? value : 'default';
      case 'eyebrows':
        const allowed = {'default', 'angry', 'angryNatural', 'defaultNatural', 'flatNatural', 'frownNatural', 'raisedExcited', 'raisedExcitedNatural', 'sadConcerned', 'sadConcernedNatural', 'unibrowNatural', 'upDown', 'upDownNatural'};
        return allowed.contains(value) ? value : 'default';
      case 'mouth':
        const allowed = {'default', 'concerned', 'disbelief', 'eating', 'grimace', 'sad', 'screamOpen', 'serious', 'smile', 'twinkle', 'vomit'};
        return allowed.contains(value) ? value : 'default';
      default:
        return value;
    }
  }

  List<ShopItem> _getEquippedCustomItems(AppState appState) {
    final List<ShopItem> equippedCustoms = [];
    for (final value in _avatarState.values) {
      bool found = false;
      for (final shopItem in appState.shopItems) {
        if (shopItem.assetVariantId == value && shopItem.isCustom) {
          equippedCustoms.add(shopItem);
          found = true;
          break;
        }
      }
      if (!found) {
        if (value == 'cyberpunk_glasses_01') {
          equippedCustoms.add(ShopItem(
            id: 'cyberpunk_glasses_01',
            assetCategory: 'accessories',
            assetVariantId: 'cyberpunk_glasses_01',
            name: 'Cyberpunk Glasses',
            priceCoins: 250,
            isProExclusive: false,
            createdAt: DateTime.now(),
            isCustom: true,
            customSvgUrl: 'https://xpcrkseelgwcbfqzkjzm.supabase.co/storage/v1/object/public/shop_items/item_cyber_visor_02.svg',
            layerPriority: 6,
          ));
        } else if (value == 'cyber_hoodie_01') {
          equippedCustoms.add(ShopItem(
            id: 'cyber_hoodie_01',
            assetCategory: 'clothing',
            assetVariantId: 'cyber_hoodie_01',
            name: 'Neon Cyber-Hoodie',
            priceCoins: 200,
            isProExclusive: false,
            createdAt: DateTime.now(),
            isCustom: true,
            customSvgUrl: 'https://xpcrkseelgwcbfqzkjzm.supabase.co/storage/v1/object/public/shop_items/item_cyber_hoodie_01.svg',
            layerPriority: 3,
          ));
        } else if (value == 'cyber_beanie_01') {
          equippedCustoms.add(ShopItem(
            id: 'cyber_beanie_01',
            assetCategory: 'top',
            assetVariantId: 'cyber_beanie_01',
            name: 'Cyberpunk Neon Beanie',
            priceCoins: 220,
            isProExclusive: false,
            createdAt: DateTime.now(),
            isCustom: true,
            customSvgUrl: 'https://xpcrkseelgwcbfqzkjzm.supabase.co/storage/v1/object/public/shop_items/item_cyber_beanie_01.svg',
            layerPriority: 7,
          ));
        }
      }
    }
    return equippedCustoms;
  }

  DiceBearRequest get _currentDiceBearRequest {
    final accessoriesVal = _sanitizeVariant('accessories', _avatarState['accessories']);
    final facialHairVal = _sanitizeVariant('facialHair', _avatarState['facialHair']);
    final topVal = _sanitizeVariant('top', _avatarState['top']);
    final clothingVal = _sanitizeVariant('clothing', _avatarState['clothing']);
    final eyesVal = _sanitizeVariant('eyes', _avatarState['eyes']);
    final eyebrowsVal = _sanitizeVariant('eyebrows', _avatarState['eyebrows']);
    final mouthVal = _sanitizeVariant('mouth', _avatarState['mouth']);

    return DiceBearRequest<DiceBearAvataaarsOptions>(
      style: DiceBearStyle.avataaars,
      coreOptions: DiceBearCoreOptions(
        seed: _avatarState['seed'] ?? 'default',
        backgroundColor: DiceBearCoreOptions.fromColor(Theme.of(context).colorScheme.primaryContainer),
      ),
      styleOptions: DiceBearAvataaarsOptions(
        skinColor: [_avatarState['skinColor'] ?? 'edb98a'],
        hairColor: [_avatarState['hairColor'] ?? '2c1b18'],
        facialHairColor: [_avatarState['facialHairColor'] ?? '2c1b18'],
        hatColor: [_avatarState['hatColor'] ?? '262e33'],
        accessoriesColor: [_avatarState['accessoriesColor'] ?? '262e33'],
        clothesColor: [_avatarState['clothingColor'] ?? '65c9ff'],
        top: [topVal],
        clothing: [clothingVal],
        accessories: accessoriesVal == 'blank' ? [] : [accessoriesVal],
        eyes: [eyesVal],
        eyebrows: [eyebrowsVal],
        mouth: [mouthVal],
        facialHair: facialHairVal == 'blank' ? [] : [facialHairVal],
        accessoriesProbability: accessoriesVal == 'blank' ? 0 : 100,
        facialHairProbability: facialHairVal == 'blank' ? 0 : 100,
      ),
    );
  }

  String _mapCategoryToDbKey(String category) {
    switch (category) {
      case 'Hair & Hats': return 'top';
      case 'Clothing': return 'clothing';
      case 'Accessories': return 'accessories';
      case 'Eyes': return 'eyes';
      case 'Eyebrows': return 'eyebrows';
      case 'Mouth': return 'mouth';
      case 'Facial Hair': return 'facialHair';
      default: return 'top';
    }
  }

  /// Returns the active avatar asset list dynamically populated from Supabase shop_items DB.
  List<AvatarAsset> _getActiveList(AppState appState) {
    List<AvatarAsset> staticList;
    switch (_activeCategory) {
      case 'Hair & Hats': staticList = AvatarLibrary.tops; break;
      case 'Clothing': staticList = AvatarLibrary.clothing; break;
      case 'Accessories': staticList = AvatarLibrary.accessories; break;
      case 'Eyes': staticList = AvatarLibrary.eyes; break;
      case 'Eyebrows': staticList = AvatarLibrary.eyebrows; break;
      case 'Mouth': staticList = AvatarLibrary.mouths; break;
      case 'Facial Hair': staticList = AvatarLibrary.facialHair; break;
      default: return [];
    }

    final String dbCategory = _mapCategoryToDbKey(_activeCategory);

    // Map server items for this category
    final Map<String, AvatarAsset> combinedMap = {};

    // 1. Add static defaults as base
    for (final item in staticList) {
      combinedMap[item.apiValue] = item;
    }

    // 2. Override / Add items dynamically from Supabase DB (appState.shopItems)
    for (final shopItem in appState.shopItems) {
      if (shopItem.assetCategory == dbCategory) {
        combinedMap[shopItem.assetVariantId] = AvatarAsset(
          apiValue: shopItem.assetVariantId,
          label: shopItem.name,
          coinPrice: shopItem.priceCoins,
          isProExclusive: shopItem.isProExclusive,
          isPremium: shopItem.isProExclusive || shopItem.priceCoins > 0,
        );
      }
    }

    List<AvatarAsset> resultList = combinedMap.values.toList();

    // Apply Shop filters
    if (_shopFilter == 'owned') {
      resultList = resultList.where((a) => appState.isAvatarAssetUnlocked(a)).toList();
    } else if (_shopFilter == 'shop') {
      resultList = resultList.where((a) => a.coinPrice > 0 && !appState.isAvatarAssetUnlocked(a)).toList();
    } else if (_shopFilter == 'pro') {
      resultList = resultList.where((a) => a.isProExclusive).toList();
    }

    // Premium/purchased items float to the top
    return [...resultList.where((a) => a.isPremium || a.coinPrice > 0), ...resultList.where((a) => !a.isPremium && a.coinPrice == 0)];
  }

  String _getActiveStateKey() {
    switch (_activeCategory) {
      case 'Hair & Hats': return 'top';
      case 'Clothing': return 'clothing';
      case 'Accessories': return 'accessories';
      case 'Eyes': return 'eyes';
      case 'Eyebrows': return 'eyebrows';
      case 'Mouth': return 'mouth';
      case 'Facial Hair': return 'facialHair';
      default: return 'top';
    }
  }

  List<String>? _getActiveColorList() {
    switch (_activeCategory) {
      case 'Hair & Hats': return AvatarLibrary.hairColors; 
      case 'Skin': return AvatarLibrary.skinColors;
      case 'Clothing': return AvatarLibrary.clothingColors;
      case 'Accessories': return AvatarLibrary.accessoriesColors;
      case 'Facial Hair': return AvatarLibrary.facialHairColors;
      default: return null;
    }
  }

  String? _getActiveColorKey() {
    switch (_activeCategory) {
      case 'Hair & Hats': return 'hairColor';
      case 'Skin': return 'skinColor';
      case 'Clothing': return 'clothingColor';
      case 'Accessories': return 'accessoriesColor';
      case 'Facial Hair': return 'facialHairColor';
      default: return null;
    }
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    super.dispose();
  }

  Future<void> _pickCustomImage() async {
    try {
      final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
      if (image != null) {
        setState(() {
          _currentAvatar = image.path;
        });
      }
    } catch (e) {
      if (mounted) {
        FlexiUI.showErrorSnackBar(
          context,
          message: 'Failed to pick image: ${ErrorMapper.map(e)}',
        );
      }
    }
  }

  void _handleSave(AppState appState, BuildContext context) {
    final name = _displayNameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Display name cannot be empty.')),
      );
      return;
    }
    if (name.length > 30) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Display name must be 30 characters or fewer.')),
      );
      return;
    }
    // Build the final high-res 340x340 request
    final saveRequest = DiceBearRequest<DiceBearAvataaarsOptions>(
      style: DiceBearStyle.avataaars,
      coreOptions: DiceBearCoreOptions(
        seed: _avatarState['seed'] ?? 'default',
        size: 340, // STRICT DIMENSION ENFORCEMENT
      ),
      styleOptions: _currentDiceBearRequest.styleOptions as DiceBearAvataaarsOptions?,
    );

    // Convert to PNG for Flutter compatibility
    final String finalAvatarUrl = saveRequest.uri.toString().replaceAll('/svg', '/png');

    appState.updateProfile(
      newDisplayName: name,
      newUserAvatar: finalAvatarUrl,
      newAvatarState: _avatarState,
    );
    _currentAvatar = finalAvatarUrl; // Update local state for immediate feedback
    setState(() => _isEditing = false);
  }

  void _showPurchaseDialog(BuildContext context, AppState appState, AvatarAsset asset, String stateKey) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Find matching server item (for RPC purchase)
    ShopItem? serverItem;
    try {
      serverItem = appState.shopItems.firstWhere(
        (item) => item.assetVariantId == asset.apiValue,
      );
    } catch (_) {
      serverItem = null;
    }

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      backgroundColor: isDark ? const Color(0xFF1E1E2E) : Colors.white,
      builder: (ctx) {
        final canAfford = appState.userCoins >= asset.coinPrice;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.shopping_bag_outlined, color: Colors.amber, size: 40),
                const SizedBox(height: 12),
                Text(
                  'Unlock Custom Look',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Unlock "${asset.label}" permanently for your avatar.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
                // Server-validated badge
                if (serverItem != null) ...[  
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.verified_outlined, size: 12, color: Colors.green[600]),
                        const SizedBox(width: 4),
                        Text(
                          'Server-Validated Purchase',
                          style: TextStyle(fontSize: 10.5, color: Colors.green[700], fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Price: ',
                      style: TextStyle(
                        fontSize: 15,
                        color: isDark ? Colors.grey[300] : Colors.grey[700],
                      ),
                    ),
                    const Icon(Icons.monetization_on_rounded, color: Colors.amber, size: 18),
                    const SizedBox(width: 4),
                    Text(
                      '${asset.coinPrice}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.amber,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Your Balance: 🪙 ${appState.userCoins} Coins',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 28),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: canAfford
                            ? () async {
                                Navigator.pop(ctx);
                                try {
                                  final success = await appState.purchaseAvatarAsset(asset);
                                  if (success && mounted) {
                                    setState(() => _avatarState[stateKey] = asset.apiValue);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('🎉 "${asset.label}" unlocked${serverItem != null ? ' (server-verified)' : ''}!'),
                                        backgroundColor: Colors.green,
                                      ),
                                    );
                                  }
                                } on ShopPurchaseException catch (e) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('❌ ${e.message}'),
                                        backgroundColor: Colors.red[700],
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    FlexiUI.showErrorSnackBar(
                                      context,
                                      message: 'Purchase failed: ${ErrorMapper.map(e)}',
                                    );
                                  }
                                }
                              }
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.amber.shade600,
                          foregroundColor: Colors.white,
                        ),
                        child: Text(canAfford ? 'Unlock' : 'Not Enough Coins'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildShopFilterChip(String filter, String label, bool isDark, Color primaryColor) {
    final isActive = _shopFilter == filter;
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: ChoiceChip(
        label: Text(label),
        selected: isActive,
        onSelected: (_) {
          setState(() {
            _shopFilter = filter;
          });
        },
        selectedColor: primaryColor,
        labelStyle: TextStyle(
          color: isActive ? Colors.white : (isDark ? Colors.grey[300] : Colors.grey[700]),
          fontSize: 12,
          fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }

  Widget _buildCategoryChip(String category, IconData icon, bool isDark, Color primaryColor) {
    final isActive = _activeCategory == category;
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: ChoiceChip(
        avatar: Icon(
          icon,
          size: 14,
          color: isActive ? Colors.white : (isDark ? Colors.amber[200] : Colors.amber[700]),
        ),
        label: Text(category),
        selected: isActive,
        onSelected: (_) {
          setState(() {
            _activeCategory = category;
            _shopFilter = 'all'; // reset shop filter
          });
        },
        selectedColor: Colors.amber.shade600,
        backgroundColor: isDark ? const Color(0xFF1E1E2E) : Colors.amber.withValues(alpha: 0.05),
        labelStyle: TextStyle(
          color: isActive ? Colors.white : (isDark ? Colors.grey[300] : Colors.grey[700]),
          fontSize: 12,
          fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isActive ? Colors.amber.shade700 : Colors.amber.withValues(alpha: 0.2),
            width: 1,
          ),
        ),
      ),
    );
  }

  int _calculateStreak(AppState appState) {
    if (appState.recentEntries.isEmpty) return 0;

    final dates = appState.recentEntries.map((e) => e.createdAt).toList();
    dates.sort((a, b) => b.compareTo(a));

    int streak = 0;
    DateTime now = DateTime.now();
    DateTime today = DateTime(now.year, now.month, now.day);
    DateTime yesterday = today.subtract(const Duration(days: 1));

    final uniqueDates = dates
        .map((d) {
          final localD = d.toLocal();
          return '${localD.year}-${localD.month}-${localD.day}';
        })
        .toSet();

    DateTime checkDate;
    if (uniqueDates.contains('${today.year}-${today.month}-${today.day}')) {
      checkDate = today;
    } else if (uniqueDates.contains(
      '${yesterday.year}-${yesterday.month}-${yesterday.day}',
    )) {
      checkDate = yesterday;
    } else {
      return 0;
    }

    while (true) {
      if (uniqueDates.contains(
        '${checkDate.year}-${checkDate.month}-${checkDate.day}',
      )) {
        streak++;
        checkDate = checkDate.subtract(const Duration(days: 1));
      } else {
        break;
      }
    }

    return streak;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final appState = Provider.of<AppState>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final int trackerCount = appState.trackers.length;
    final now = DateTime.now();
    final int monthlyAnalysesCount = appState.overallAnalyses.where((a) {
      return a.createdAt.year == now.year && a.createdAt.month == now.month;
    }).length;

    return SakuraBackground(
      isEnabled: appState.activeTheme == 'blossom',
      child: Scaffold(
        backgroundColor: appState.activeTheme == 'blossom' ? Colors.transparent : null,
        appBar: AppBar(
        title: const Text(
          'Profile',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
        ),
        actions: [
          StreamBuilder<AuthState>(
            stream: Supabase.instance.client.auth.onAuthStateChange,
            builder: (context, snapshot) {
              final session = snapshot.data?.session
                  ?? Supabase.instance.client.auth.currentSession;
              final isAnonymous = Supabase.instance.client.auth.currentUser?.isAnonymous ?? true;
              if (session == null || isAnonymous) return const SizedBox.shrink();
              return IconButton(
                onPressed: () async {
                  await TelemetryService().logEvent('sign_out_clicked');
                  try {
                    await AuthService().signOutUser(appState);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Logged out safely.')),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      FlexiUI.showErrorSnackBar(
                        context,
                        message: 'Logout failed: ${ErrorMapper.map(e)}',
                      );
                    }
                  }
                },
                icon: const Icon(Icons.logout),
                tooltip: 'Log Out',
              );
            },
          ),
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              );
            },
            icon: Icon(
              Icons.settings,
              color: isDark ? Colors.white : Colors.black,
            ),
            tooltip: 'Settings',
          ),
          if (!_isEditing)
            IconButton(
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (context) => const FeedbackModal(),
                );
              },
              icon: Icon(
                Icons.feedback_outlined,
                color: colors.primary,
              ),
              tooltip: 'Send Feedback',
            ),
          if (_isEditing)
            TextButton(
              onPressed: () {
                _handleSave(appState, context);
              },
              child: Text(
                'Save',
                style: TextStyle(
                  color: colors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: Supabase.instance.client
            .from('profiles')
            .stream(primaryKey: ['id'])
            .eq('id', Supabase.instance.client.auth.currentUser?.id ?? ''),
        builder: (context, snapshot) {
          UserProfile? liveProfile;
          if (snapshot.hasData && snapshot.data!.isNotEmpty) {
            liveProfile = UserProfile.fromJson(snapshot.data!.first);
          }
          final displayProfile = liveProfile ?? appState.profile;

          // Sync the controller if not actively editing so it matches live DB data
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (!_isEditing && displayProfile != null) {
              final liveDisplayName = displayProfile.displayName;
              if (liveDisplayName != null && _displayNameController.text != liveDisplayName) {
                _displayNameController.text = liveDisplayName;
              }

              final liveAvatar = displayProfile.avatarUrl;
              if (liveAvatar != null && liveAvatar.isNotEmpty && _currentAvatar != liveAvatar) {
                setState(() {
                  _currentAvatar = liveAvatar;
                });
              }

              final liveAvatarState = displayProfile.avatarState;
              if (liveAvatarState != null && liveAvatarState.isNotEmpty) {
                bool needsStateUpdate = false;
                for (var key in liveAvatarState.keys) {
                  if (_avatarState[key] != liveAvatarState[key].toString()) {
                    needsStateUpdate = true;
                    break;
                  }
                }
                if (!needsStateUpdate) {
                  for (var key in _avatarState.keys) {
                    if (key != 'seed' && liveAvatarState[key] == null) {
                      continue;
                    }
                    if (liveAvatarState[key]?.toString() != _avatarState[key]) {
                      needsStateUpdate = true;
                      break;
                    }
                  }
                }

                if (needsStateUpdate) {
                  setState(() {
                    _avatarState.clear();
                    _avatarState.addAll(Map<String, String>.from(
                      liveAvatarState.map((k, v) => MapEntry(k, v.toString())),
                    ));
                  });
                }
              }
            }
          });

          return ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            children: [
              Column(
                children: [
                  Stack(
                    children: [
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark ? colors.primary.withValues(alpha: 0.5) : colors.primary.withValues(alpha: 0.3),
                            width: 1, // Thin border
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.05),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: Container(
                            color: isDark ? Colors.grey[800] : Colors.grey[200],
                            child: _currentAvatar.isNotEmpty && File(_currentAvatar).existsSync()
                                ? Image.file(File(_currentAvatar), fit: BoxFit.cover)
                                : (_currentAvatar.isNotEmpty && !_currentAvatar.contains('dicebear.com') && _currentAvatar.startsWith('http'))
                                    ? Image.network(_currentAvatar, fit: BoxFit.cover)
                                    : CustomAvatarRenderer(
                                        avatarState: (displayProfile?.avatarState != null && displayProfile!.avatarState!.isNotEmpty)
                                            ? Map<String, String>.from(displayProfile.avatarState!.map((k, v) => MapEntry(k, v.toString())))
                                            : _avatarState,
                                        equippedCustomItems: _getEquippedCustomItems(appState),
                                        size: 96,
                                      ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: () {
                            if (!_isEditing) {
                              setState(() => _isEditing = true);
                            } else {
                              _pickCustomImage();
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: colors.primary,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.2),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.edit,
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  if (_isEditing) ...[
                    // Display Name field — only editable field
                    TextField(
                      controller: _displayNameController,
                      textAlign: TextAlign.center,
                      maxLength: 30,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Display Name',
                        hintText: 'How you appear in the app',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        filled: true,
                        fillColor: isDark ? colors.surfaceContainerLowest : Colors.white,
                        counterText: '${_displayNameController.text.length}/30',
                      ),
                      onChanged: (_) => setState(() {}), // rebuild counter
                    ),
                    const SizedBox(height: 16),

                    const Text(
                      'Customize your avatar:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),

                    // 1. The Live Preview Stage (Animated for smooth transitions)
                    Center(
                      child: Column(
                        children: [
                          // Store Coin Banner
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Colors.amber.withValues(alpha: 0.35),
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.monetization_on_rounded,
                                  color: Colors.amber,
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'My Coin Store Balance: ',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? Colors.grey[300] : Colors.grey[700],
                                  ),
                                ),
                                Text(
                                  '${appState.userCoins}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.amber,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: CustomAvatarRenderer(
                              key: ValueKey(_avatarState.values.join('_')),
                              avatarState: _avatarState,
                              equippedCustomItems: _getEquippedCustomItems(appState),
                              size: 150,
                            ),
                          ),
                          const SizedBox(height: 8),
                          // Server shop catalog status badge
                          if (appState.isShopLoading)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 10,
                                  height: 10,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.5,
                                    color: isDark ? Colors.grey[400] : Colors.grey[500],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Loading shop catalog...',
                                  style: TextStyle(fontSize: 10, color: isDark ? Colors.grey[500] : Colors.grey[500]),
                                ),
                              ],
                            )
                          else if (appState.shopItems.isNotEmpty)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.cloud_done_rounded, size: 11, color: Colors.green[500]),
                                const SizedBox(width: 4),
                                Text(
                                  '${appState.shopItems.length} items in server catalog · ${appState.serverUnlockedVariants.length} owned',
                                  style: TextStyle(fontSize: 10, color: isDark ? Colors.grey[500] : Colors.grey[500]),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 2. The Category Selector (Horizontal scrollable chips)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: [
                          _buildCategoryChip('Hair & Hats', Icons.face, isDark, colors.primary),
                          _buildCategoryChip('Clothing', Icons.checkroom_rounded, isDark, colors.primary),
                          _buildCategoryChip('Accessories', Icons.accessibility_new_rounded, isDark, colors.primary),
                          _buildCategoryChip('Eyes', Icons.visibility_rounded, isDark, colors.primary),
                          _buildCategoryChip('Eyebrows', Icons.face_retouching_natural_rounded, isDark, colors.primary),
                          _buildCategoryChip('Mouth', Icons.sentiment_satisfied_alt_rounded, isDark, colors.primary),
                          _buildCategoryChip('Facial Hair', Icons.face_retouching_natural, isDark, colors.primary),
                          _buildCategoryChip('Skin', Icons.color_lens_rounded, isDark, colors.primary),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Shop Filters
                    if (_activeCategory != 'Skin') ...[
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildShopFilterChip('all', 'All Items', isDark, colors.primary),
                            _buildShopFilterChip('owned', 'Owned / Free', isDark, colors.primary),
                            _buildShopFilterChip('shop', 'Shop (🪙)', isDark, colors.primary),
                            _buildShopFilterChip('pro', 'Pro Exclusive', isDark, colors.primary),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // 3. The Horizontal Wheel (Visual Thumbnails in 2 rows)
                    if (_activeCategory != 'Skin')
                      SizedBox(
                        height: 200,
                        child: GridView.builder(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                            childAspectRatio: 1.05,
                          ),
                          itemCount: _getActiveList(appState).length,
                          itemBuilder: (context, index) {
                            final asset = _getActiveList(appState)[index];
                            final String stateKey = _getActiveStateKey();
                            final bool isSelected = _avatarState[stateKey] == asset.apiValue;

                            // Check if item is a custom SVG item
                            ShopItem? customShopItem;
                            try {
                              customShopItem = appState.shopItems.firstWhere(
                                (item) => item.assetVariantId == asset.apiValue && item.isCustom,
                              );
                            } catch (_) {
                              if (asset.apiValue == 'cyberpunk_glasses_01') {
                                customShopItem = ShopItem(
                                  id: 'cyberpunk_glasses_01',
                                  assetCategory: 'accessories',
                                  assetVariantId: 'cyberpunk_glasses_01',
                                  name: 'Cyberpunk Glasses',
                                  priceCoins: 250,
                                  isProExclusive: false,
                                  createdAt: DateTime.now(),
                                  isCustom: true,
                                  customSvgUrl: 'https://xpcrkseelgwcbfqzkjzm.supabase.co/storage/v1/object/public/shop_items/item_cyber_visor_02.svg',
                                  layerPriority: 6,
                                );
                              } else if (asset.apiValue == 'cyber_hoodie_01') {
                                customShopItem = ShopItem(
                                  id: 'cyber_hoodie_01',
                                  assetCategory: 'clothing',
                                  assetVariantId: 'cyber_hoodie_01',
                                  name: 'Neon Cyber-Hoodie',
                                  priceCoins: 200,
                                  isProExclusive: false,
                                  createdAt: DateTime.now(),
                                  isCustom: true,
                                  customSvgUrl: 'https://xpcrkseelgwcbfqzkjzm.supabase.co/storage/v1/object/public/shop_items/item_cyber_hoodie_01.svg',
                                  layerPriority: 3,
                                );
                              } else if (asset.apiValue == 'cyber_beanie_01') {
                                customShopItem = ShopItem(
                                  id: 'cyber_beanie_01',
                                  assetCategory: 'top',
                                  assetVariantId: 'cyber_beanie_01',
                                  name: 'Cyberpunk Neon Beanie',
                                  priceCoins: 220,
                                  isProExclusive: false,
                                  createdAt: DateTime.now(),
                                  isCustom: true,
                                  customSvgUrl: 'https://xpcrkseelgwcbfqzkjzm.supabase.co/storage/v1/object/public/shop_items/item_cyber_beanie_01.svg',
                                  layerPriority: 7,
                                );
                              }
                            }

                            final previewState = Map<String, String>.from(_avatarState);
                            previewState[stateKey] = asset.apiValue;

                            final previewTop = _sanitizeVariant('top', previewState['top']);
                            final previewClothing = _sanitizeVariant('clothing', previewState['clothing']);
                            final previewAcc = _sanitizeVariant('accessories', previewState['accessories']);
                            final previewEyes = _sanitizeVariant('eyes', previewState['eyes']);
                            final previewBrows = _sanitizeVariant('eyebrows', previewState['eyebrows']);
                            final previewMouth = _sanitizeVariant('mouth', previewState['mouth']);
                            final previewFH = _sanitizeVariant('facialHair', previewState['facialHair']);

                            final previewRequest = DiceBearRequest<DiceBearAvataaarsOptions>(
                              style: DiceBearStyle.avataaars,
                              coreOptions: DiceBearCoreOptions(seed: _avatarState['seed'] ?? 'default'),
                              styleOptions: DiceBearAvataaarsOptions(
                                skinColor: [_avatarState['skinColor'] ?? 'edb98a'],
                                hairColor: [_avatarState['hairColor'] ?? '2c1b18'],
                                facialHairColor: [_avatarState['facialHairColor'] ?? '2c1b18'],
                                hatColor: [_avatarState['hatColor'] ?? '262e33'],
                                accessoriesColor: [_avatarState['accessoriesColor'] ?? '262e33'],
                                clothesColor: [_avatarState['clothingColor'] ?? '65c9ff'],
                                top: [previewTop],
                                clothing: [previewClothing],
                                accessories: previewAcc == 'blank' ? [] : [previewAcc],
                                eyes: [previewEyes],
                                eyebrows: [previewBrows],
                                mouth: [previewMouth],
                                facialHair: previewFH == 'blank' ? [] : [previewFH],
                                accessoriesProbability: previewAcc == 'blank' ? 0 : 100,
                                facialHairProbability: previewFH == 'blank' ? 0 : 100,
                              ),
                            );

                            final isUnlocked = appState.isAvatarAssetUnlocked(asset);

                            return GestureDetector(
                              onTap: () {
                                if (isUnlocked) {
                                  setState(() => _avatarState[stateKey] = asset.apiValue);
                                } else {
                                  if (asset.isProExclusive) {
                                    attemptProAction(context, () {});
                                  } else if (asset.coinPrice > 0) {
                                    _showPurchaseDialog(context, appState, asset, stateKey);
                                  }
                                }
                              },
                              child: Container(
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? colors.primary.withValues(alpha: 0.1)
                                      : (isDark ? Colors.grey[800] : Colors.grey[100]),
                                  border: Border.all(
                                    color: isSelected
                                        ? colors.primary
                                        : (!isUnlocked
                                            ? (asset.isProExclusive ? Colors.deepPurple.shade300 : Colors.amber.shade300)
                                            : Colors.transparent),
                                    width: 2,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Stack(
                                  children: [
                                    Center(
                                      child: customShopItem != null
                                          ? CustomAvatarRenderer(
                                              avatarState: previewState,
                                              equippedCustomItems: [customShopItem],
                                              size: 70,
                                              backgroundColor: Colors.transparent,
                                            )
                                          : previewRequest.toImage(width: 70, height: 70),
                                    ),
                                    
                                    // Lock / Price Tags
                                    if (!isUnlocked) ...[
                                      // Lock Icon Overlay
                                      Positioned(
                                        top: 4,
                                        left: 4,
                                        child: Container(
                                          padding: const EdgeInsets.all(2),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.5),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            asset.isProExclusive ? Icons.lock_outline : Icons.lock_outline_rounded,
                                            color: asset.isProExclusive ? Colors.deepPurple[200] : Colors.amber[200],
                                            size: 11,
                                          ),
                                        ),
                                      ),
                                      // Pro Badge or Coin Price Tag
                                      Positioned(
                                        top: 4,
                                        right: 4,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                                          decoration: BoxDecoration(
                                            color: asset.isProExclusive ? Colors.deepPurple.withValues(alpha: 0.85) : Colors.amber.withValues(alpha: 0.85),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            asset.isProExclusive ? 'PRO' : '🪙${asset.coinPrice}',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 7.5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ] else if (asset.isProExclusive || asset.coinPrice > 0) ...[
                                      // Unlocked indicator
                                      const Positioned(
                                        top: 4,
                                        right: 4,
                                        child: Icon(
                                          Icons.check_circle_rounded,
                                          color: Colors.green,
                                          size: 13,
                                        ),
                                      ),
                                    ],
                                    Positioned(
                                      bottom: 4,
                                      left: 0,
                                      right: 0,
                                      child: Text(
                                        asset.label,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(fontSize: 10),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),

                    // 4. Slick Color Selector (Circular Swatches)
                    if (_getActiveColorList() != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Pick $_activeCategory Color:',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 45,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: _getActiveColorList()!.length,
                          itemBuilder: (context, cIndex) {
                            final hex = _getActiveColorList()![cIndex];
                            final colorKey = _getActiveColorKey()!;
                            final isSelected = _avatarState[colorKey] == hex;
                            return GestureDetector(
                              onTap: () => setState(() => _avatarState[colorKey] = hex),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: 38,
                                height: 38,
                                margin: const EdgeInsets.only(right: 12),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(int.parse("0xFF$hex")),
                                  border: Border.all(
                                    color: isSelected ? colors.primary : Colors.white.withValues(alpha: 0.3),
                                    width: isSelected ? 3 : 1,
                                  ),
                                  boxShadow: isSelected
                                      ? [BoxShadow(color: colors.primary.withValues(alpha: 0.4), blurRadius: 8)]
                                      : [],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _pickCustomImage,
                      icon: const Icon(Icons.photo_library),
                      label: const Text('Choose Custom Photo'),
                    ),
                  ] else ...[
                    Text(
                      displayProfile?.displayName ?? appState.getDisplayName(),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    // Only display username text if properly signed in
                    if (appState.isAuthenticated && !(Supabase.instance.client.auth.currentUser?.isAnonymous ?? true) && displayProfile?.username?.isNotEmpty == true) ...[
                      const SizedBox(height: 4),
                      Text(
                        '@${displayProfile?.username ?? ""}',
                        style: TextStyle(
                          fontSize: 14,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                    ],
                    if (!appState.isAuthenticated || (Supabase.instance.client.auth.currentUser?.isAnonymous ?? true)) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 8.0),
                        child: Text(
                          'Guest Account',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: colors.primary,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const LoginScreen()),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Sign In to Sync Data'),
                      ),
                    ],
                  ],
                ],
              ),

              const SizedBox(height: 32),

              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      decoration: BoxDecoration(
                        color: isDark ? colors.surfaceContainerLowest : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.list_alt,
                            color: colors.primary,
                            size: 32,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '$trackerCount',
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Active Trackers',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.2,
                              color: isDark ? Colors.grey[500] : Colors.grey[500],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      decoration: BoxDecoration(
                        color: isDark ? colors.surfaceContainerLowest : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.psychology,
                            color: colors.primary,
                            size: 32,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '$monthlyAnalysesCount',
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Analyses Generated',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.0,
                              color: isDark ? Colors.grey[500] : Colors.grey[500],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 32),

              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: appState.hasJoinedWaitlist
                        ? [Colors.amber[700]!, Colors.orange[900]!]
                        : [colors.primary, Colors.indigo],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color:
                          (appState.hasJoinedWaitlist
                                  ? Colors.orange
                                  : colors.primary)
                              .withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          appState.isPro
                              ? Icons.auto_awesome
                              : Icons.workspace_premium,
                          color: Colors.yellow,
                          size: 24,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          appState.isPro
                              ? 'FlexiTrack Pro Active'
                              : 'FlexiTrack Pro',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      appState.isPro
                          ? 'You have full access to cloud sync, unlimited AI analysis, and all premium features.'
                          : 'Unlock cloud sync across devices, custom AI notification routines, and exclusive themes.',
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.1),
                          width: 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'PRO FEATURES',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 10,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: const [
                              Icon(Icons.cloud_done_rounded, color: Colors.amberAccent, size: 16),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Cloud Sync & Automatic Backup Across Devices',
                                  style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: const [
                              Icon(Icons.auto_awesome, color: Colors.amberAccent, size: 16),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Custom AI Focus Notification Routines',
                                  style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: const [
                              Icon(Icons.palette_rounded, color: Colors.amberAccent, size: 16),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Exclusive Blossom Themes & Custom Profile Badges',
                                  style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (!appState.isPro)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () {
                            attemptProAction(context, () {});
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: colors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 0,
                          ),
                          child: const Text(
                            'Upgrade to Pro',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      )
                    else ...[
                      if (displayProfile?.proStartedDate != null)
                        Text(
                          'PRO MEMBER SINCE ${DateFormat('MMMM d, yyyy').format(displayProfile!.proStartedDate!).toUpperCase()}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                            fontSize: 12,
                          ),
                        )
                      else
                        const Text(
                          'PRO MEMBER',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 120),
            ],
          );
        },
      ),
    ));
  }
}
