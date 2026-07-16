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
import 'package:dice_bear/dice_bear.dart';
import '../utils/avatar_assets.dart';
import 'package:intl/intl.dart';
import '../utils/error_mapper.dart';
import '../widgets/flexi_error_ui.dart';
import '../widgets/sakura_background.dart';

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
  }

  DiceBearRequest get _currentDiceBearRequest {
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
        top: [_avatarState['top'] ?? 'shortFlat'],
        clothing: [_avatarState['clothing'] ?? 'hoodie'],
        accessories: (_avatarState['accessories'] ?? 'blank') == 'blank' ? [] : [_avatarState['accessories']!],
        eyes: [_avatarState['eyes'] ?? 'default'],
        eyebrows: [_avatarState['eyebrows'] ?? 'default'],
        mouth: [_avatarState['mouth'] ?? 'default'],
        facialHair: (_avatarState['facialHair'] ?? 'blank') == 'blank' ? [] : [_avatarState['facialHair']!],
        accessoriesProbability: (_avatarState['accessories'] ?? 'blank') == 'blank' ? 0 : 100,
        facialHairProbability: (_avatarState['facialHair'] ?? 'blank') == 'blank' ? 0 : 100,
      ),
    );
  }

  /// Returns the active avatar asset list with premium items sorted to the top.
  List<AvatarAsset> _getActiveList() {
    List<AvatarAsset> list;
    switch (_activeCategory) {
      case 'Hair & Hats': list = AvatarLibrary.tops; break;
      case 'Clothing': list = AvatarLibrary.clothing; break;
      case 'Accessories': list = AvatarLibrary.accessories; break;
      case 'Eyes': list = AvatarLibrary.eyes; break;
      case 'Eyebrows': list = AvatarLibrary.eyebrows; break;
      case 'Mouth': list = AvatarLibrary.mouths; break;
      case 'Facial Hair': list = AvatarLibrary.facialHair; break;
      default: return [];
    }
    // Premium items float to the top of the list
    return [...list.where((a) => a.isPremium), ...list.where((a) => !a.isPremium)];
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

    final int streak = _calculateStreak(appState);
    final int trackerCount = appState.trackers.length;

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
                            child: _currentAvatar.startsWith('http')
                                ? Image.network(_currentAvatar, fit: BoxFit.cover)
                                : _currentAvatar.isNotEmpty && File(_currentAvatar).existsSync()
                                    ? Image.file(File(_currentAvatar), fit: BoxFit.cover)
                                    // THE FALLBACK: Generate default DiceBear if data is wiped
                                    : Image.network('https://api.dicebear.com/9.x/avataaars/png?seed=guest&size=340', fit: BoxFit.cover),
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
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: _currentDiceBearRequest.toImage(
                          key: ValueKey(_currentDiceBearRequest.uri.toString()), // Forces animation on change
                          width: 150,
                          height: 150,
                          fit: BoxFit.contain,
                          placeholderBuilder: (context) => const Center(child: CircularProgressIndicator()),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 2. The Category Dropdown
                    DropdownButton<String>(
                      value: _activeCategory,
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(value: 'Hair & Hats', child: Text('Hair & Hats')),
                        DropdownMenuItem(value: 'Clothing', child: Text('Clothing')),
                        DropdownMenuItem(value: 'Accessories', child: Text('Accessories')),
                        DropdownMenuItem(value: 'Eyes', child: Text('Eyes')),
                        DropdownMenuItem(value: 'Eyebrows', child: Text('Eyebrows')),
                        DropdownMenuItem(value: 'Mouth', child: Text('Mouth')),
                        DropdownMenuItem(value: 'Facial Hair', child: Text('Facial Hair')),
                        DropdownMenuItem(value: 'Skin', child: Text('Skin')),
                      ],
                      onChanged: (val) => setState(() => _activeCategory = val!),
                    ),
                    const SizedBox(height: 12),

                    // 3. The Horizontal Wheel (Visual Thumbnails)
                    if (_activeCategory != 'Skin')
                      SizedBox(
                        height: 100,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          itemCount: _getActiveList().length,
                          itemBuilder: (context, index) {
                            final asset = _getActiveList()[index];
                            final String stateKey = _getActiveStateKey();
                            final bool isSelected = _avatarState[stateKey] == asset.apiValue;

                            // MINI AVATAR HACK: Show what the user would look like WITH THIS ITEM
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
                                top: stateKey == 'top' ? [asset.apiValue] : [_avatarState['top'] ?? 'shortFlat'],
                                clothing: stateKey == 'clothing' ? [asset.apiValue] : [_avatarState['clothing'] ?? 'hoodie'],
                                accessories: stateKey == 'accessories'
                                    ? (asset.apiValue == 'blank' ? [] : [asset.apiValue])
                                    : ((_avatarState['accessories'] ?? 'blank') == 'blank' ? [] : [_avatarState['accessories']!]),
                                eyes: stateKey == 'eyes' ? [asset.apiValue] : [_avatarState['eyes'] ?? 'default'],
                                eyebrows: stateKey == 'eyebrows' ? [asset.apiValue] : [_avatarState['eyebrows'] ?? 'default'],
                                mouth: stateKey == 'mouth' ? [asset.apiValue] : [_avatarState['mouth'] ?? 'default'],
                                facialHair: stateKey == 'facialHair'
                                    ? (asset.apiValue == 'blank' ? [] : [asset.apiValue])
                                    : ((_avatarState['facialHair'] ?? 'blank') == 'blank' ? [] : [_avatarState['facialHair']!]),
                                accessoriesProbability: stateKey == 'accessories'
                                    ? (asset.apiValue == 'blank' ? 0 : 100)
                                    : ((_avatarState['accessories'] ?? 'blank') == 'blank' ? 0 : 100),
                                facialHairProbability: stateKey == 'facialHair'
                                    ? (asset.apiValue == 'blank' ? 0 : 100)
                                    : ((_avatarState['facialHair'] ?? 'blank') == 'blank' ? 0 : 100),
                              ),
                            );

                            return GestureDetector(
                              onTap: () {
                                if (asset.isPremium && !appState.isPro) {
                                  attemptProAction(context, () {});
                                  return;
                                }
                                setState(() => _avatarState[stateKey] = asset.apiValue);
                              },
                              child: Container(
                                width: 90,
                                margin: const EdgeInsets.only(right: 8),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? colors.primary.withValues(alpha: 0.1)
                                      : (isDark ? Colors.grey[800] : Colors.grey[100]),
                                  border: Border.all(
                                    color: isSelected
                                        ? colors.primary
                                        : (asset.isPremium ? Colors.amber : Colors.transparent),
                                    width: 2,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Stack(
                                  children: [
                                    Center(
                                      child: previewRequest.toImage(width: 70, height: 70),
                                    ),
                                    if (asset.isPremium)
                                      const Positioned(
                                        top: 4,
                                        right: 4,
                                        child: Icon(Icons.star, color: Colors.amber, size: 14),
                                      ),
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
                          const Icon(
                            Icons.local_fire_department,
                            color: Colors.green,
                            size: 32,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '$streak',
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Day Streak',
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
                          : 'Unlock cloud sync, unlimited AI analysis, and unlimited active trackers.',
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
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
                            'TIER DETAILS & LIMITS',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 10,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Active Trackers',
                                style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500),
                              ),
                              Text(
                                appState.isPro 
                                    ? '$trackerCount / Unlimited' 
                                    : '$trackerCount / ${MonetizationService.maxFreeTrackers}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: appState.isPro 
                                  ? 1.0 
                                  : (trackerCount / MonetizationService.maxFreeTrackers).clamp(0.0, 1.0),
                              backgroundColor: Colors.white.withValues(alpha: 0.2),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                appState.isPro 
                                    ? Colors.greenAccent 
                                    : (trackerCount >= MonetizationService.maxFreeTrackers ? Colors.orangeAccent : Colors.white),
                              ),
                              minHeight: 6,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'AI Analyses Generated',
                                style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500),
                              ),
                              Text(
                                appState.isPro 
                                    ? '${appState.freeAnalysesUsed} / Unlimited' 
                                    : '${appState.freeAnalysesUsed} / ${MonetizationService.maxFreeAnalysesPerMonth}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: appState.isPro 
                                  ? 1.0 
                                  : (appState.freeAnalysesUsed / MonetizationService.maxFreeAnalysesPerMonth).clamp(0.0, 1.0),
                              backgroundColor: Colors.white.withValues(alpha: 0.2),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                appState.isPro 
                                    ? Colors.greenAccent 
                                    : (appState.freeAnalysesUsed >= MonetizationService.maxFreeAnalysesPerMonth ? Colors.orangeAccent : Colors.white),
                              ),
                              minHeight: 6,
                            ),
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
