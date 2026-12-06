import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:dice_bear/dice_bear.dart';
import '../models/shop_item.dart';

/// Renders a dynamic avatar composing a procedural DiceBear Avataaars base
/// with zero or more custom 280x280 SVG shop items layered in priority order.
class CustomAvatarRenderer extends StatelessWidget {
  final Map<String, String> avatarState;
  final List<ShopItem> equippedCustomItems;
  final double size;
  final Color? backgroundColor;

  const CustomAvatarRenderer({
    super.key,
    required this.avatarState,
    this.equippedCustomItems = const [],
    this.size = 120,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    // Collect all asset categories overridden by equipped custom SVG items
    final Set<String> customCategories = equippedCustomItems
        .where((item) => item.isCustom)
        .map((item) => item.assetCategory)
        .toSet();

    // Sort custom items by layer priority (0=Background, 1=Back Hair, 2=Base, ..., 8=Foreground)
    final List<ShopItem> sortedCustomItems = equippedCustomItems
        .where((item) => item.isCustom && item.customSvgUrl != null && item.customSvgUrl!.isNotEmpty)
        .toList()
      ..sort((a, b) => a.layerPriority.compareTo(b.layerPriority));

    // Split items into background layers (layerPriority < 2) vs foreground layers (layerPriority > 2)
    final backgroundCustomItems = sortedCustomItems.where((item) => item.layerPriority < 2).toList();
    final foregroundCustomItems = sortedCustomItems.where((item) => item.layerPriority > 2).toList();

    // Construct DiceBear request suppressing categories covered by custom items
    final dicebearUrl = _buildDiceBearUrl(customCategories, context);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Background Custom Layers (e.g. Layer 0 = Auras, Layer 1 = Back Hair/Capes)
          ...backgroundCustomItems.map((item) => _buildCustomSvgLayer(item.customSvgUrl!)),

          // Layer 2: DiceBear Base SVG
          SvgPicture.network(
            dicebearUrl,
            width: size,
            height: size,
            fit: BoxFit.contain,
            placeholderBuilder: (ctx) => const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),

          // Foreground Custom Layers (Layers 3 to 8: Clothes, Eyes, Glasses, Hats, Pets)
          ...foregroundCustomItems.map((item) => _buildCustomSvgLayer(item.customSvgUrl!)),
        ],
      ),
    );
  }

  Widget _buildCustomSvgLayer(String url) {
    if (url.startsWith('assets/')) {
      return SvgPicture.asset(
        url,
        width: size,
        height: size,
        fit: BoxFit.contain,
      );
    }
    return SvgPicture.network(
      url,
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }

  String _sanitizeVariant(String category, String? value) {
    switch (category) {
      case 'accessories':
        const allowed = {'eyepatch', 'kurt', 'prescription01', 'prescription02', 'round', 'sunglasses', 'wayfarers'};
        return (value != null && allowed.contains(value)) ? value : 'blank';
      case 'top':
        const allowed = {'shortFlat', 'shaggyMullet', 'bigHair', 'bob', 'bun', 'curly', 'curvy', 'dreads', 'dreads01', 'dreads02', 'frida', 'frizzle', 'fro', 'froBand', 'hat', 'hijab', 'longButNotTooLong', 'miaWallace', 'shaggy', 'shavedSides', 'shortCurly', 'shortRound', 'shortWaved', 'sides', 'straight01', 'straight02', 'straightAndStrand', 'theCaesar', 'theCaesarAndSidePart', 'turban', 'winterHat1', 'winterHat02', 'winterHat03', 'winterHat04'};
        return (value != null && allowed.contains(value)) ? value : 'shortFlat';
      case 'clothing':
        const allowed = {'hoodie', 'blazerAndShirt', 'blazerAndSweater', 'collarAndSweater', 'graphicShirt', 'overall', 'shirtCrewNeck', 'shirtScoopNeck', 'shirtVNeck'};
        return (value != null && allowed.contains(value)) ? value : 'shirtCrewNeck';
      case 'facialHair':
        const allowed = {'beardLight', 'beardMajestic', 'beardMedium', 'moustacheFancy', 'moustacheMagnum'};
        return (value != null && allowed.contains(value)) ? value : 'blank';
      case 'eyes':
        const allowed = {'default', 'closed', 'cry', 'eyeRoll', 'happy', 'hearts', 'side', 'squint', 'surprised', 'wink', 'winkWacky', 'xDizzy'};
        return (value != null && allowed.contains(value)) ? value : 'default';
      case 'eyebrows':
        const allowed = {'default', 'angry', 'angryNatural', 'defaultNatural', 'flatNatural', 'frownNatural', 'raisedExcited', 'raisedExcitedNatural', 'sadConcerned', 'sadConcernedNatural', 'unibrowNatural', 'upDown', 'upDownNatural'};
        return (value != null && allowed.contains(value)) ? value : 'default';
      case 'mouth':
        const allowed = {'default', 'concerned', 'disbelief', 'eating', 'grimace', 'sad', 'screamOpen', 'serious', 'smile', 'twinkle', 'vomit'};
        return (value != null && allowed.contains(value)) ? value : 'default';
      default:
        return value ?? 'default';
    }
  }

  String _buildDiceBearUrl(Set<String> customCategories, BuildContext context) {
    // If category is custom, set to a neutral base option so DiceBear renders valid SVG underneath
    final topVal = customCategories.contains('top') ? 'shavedSides' : _sanitizeVariant('top', avatarState['top']);
    final clothingVal = customCategories.contains('clothing') ? 'shirtCrewNeck' : _sanitizeVariant('clothing', avatarState['clothing']);
    final accessoriesVal = customCategories.contains('accessories') ? 'blank' : _sanitizeVariant('accessories', avatarState['accessories']);
    final eyesVal = customCategories.contains('eyes') ? 'default' : _sanitizeVariant('eyes', avatarState['eyes']);
    final eyebrowsVal = customCategories.contains('eyebrows') ? 'default' : _sanitizeVariant('eyebrows', avatarState['eyebrows']);
    final mouthVal = customCategories.contains('mouth') ? 'default' : _sanitizeVariant('mouth', avatarState['mouth']);
    final facialHairVal = customCategories.contains('facialHair') ? 'blank' : _sanitizeVariant('facialHair', avatarState['facialHair']);

    final request = DiceBearRequest<DiceBearAvataaarsOptions>(
      style: DiceBearStyle.avataaars,
      coreOptions: DiceBearCoreOptions(
        seed: avatarState['seed'] ?? 'default',
        backgroundColor: backgroundColor != null
            ? (backgroundColor == Colors.transparent ? null : DiceBearCoreOptions.fromColor(backgroundColor!))
            : DiceBearCoreOptions.fromColor(Theme.of(context).colorScheme.primaryContainer),
      ),
      styleOptions: DiceBearAvataaarsOptions(
        skinColor: [avatarState['skinColor'] ?? 'edb98a'],
        hairColor: [avatarState['hairColor'] ?? '2c1b18'],
        facialHairColor: [avatarState['facialHairColor'] ?? '2c1b18'],
        hatColor: [avatarState['hatColor'] ?? '262e33'],
        clothesColor: [avatarState['clothingColor'] ?? '65c9ff'],
        accessoriesColor: [avatarState['accessoriesColor'] ?? '262e33'],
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

    return request.uri.toString();
  }
}
