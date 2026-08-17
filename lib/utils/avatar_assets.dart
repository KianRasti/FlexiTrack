class AvatarAsset {
  final String apiValue;
  final String label;
  final bool isPremium;
  final int coinPrice;
  final bool isProExclusive;

  const AvatarAsset({
    required this.apiValue,
    required this.label,
    this.isPremium = false,
    this.coinPrice = 0,
    this.isProExclusive = false,
  });
}

class AvatarLibrary {
  static const List<AvatarAsset> tops = [
    AvatarAsset(apiValue: 'shortFlat', label: 'Classic'),
    AvatarAsset(apiValue: 'shaggyMullet', label: 'Mullet'),
    AvatarAsset(apiValue: 'bigHair', label: 'Big Hair'),
    AvatarAsset(apiValue: 'bob', label: 'Bob'),
    AvatarAsset(apiValue: 'bun', label: 'Bun', coinPrice: 30),
    AvatarAsset(apiValue: 'curly', label: 'Curly'),
    AvatarAsset(apiValue: 'curvy', label: 'Curvy'),
    // Pro Exclusives (unlocked for Pro, locked otherwise)
    AvatarAsset(apiValue: 'dreads', label: 'Dreads', isPremium: true, isProExclusive: true),
    AvatarAsset(apiValue: 'dreads01', label: 'Dreads 01', isPremium: true, isProExclusive: true),
    AvatarAsset(apiValue: 'dreads02', label: 'Dreads 02', isPremium: true, isProExclusive: true),
    AvatarAsset(apiValue: 'frida', label: 'Frida', coinPrice: 50),
    AvatarAsset(apiValue: 'frizzle', label: 'Frizzle'),
    AvatarAsset(apiValue: 'fro', label: 'Fro', coinPrice: 30),
    AvatarAsset(apiValue: 'froBand', label: 'Fro Band'),
    AvatarAsset(apiValue: 'hat', label: 'Hat'),
    AvatarAsset(apiValue: 'hijab', label: 'Hijab'),
    AvatarAsset(apiValue: 'longButNotTooLong', label: 'Longish'),
    AvatarAsset(apiValue: 'miaWallace', label: 'Mia Wallace'),
    AvatarAsset(apiValue: 'shaggy', label: 'Shaggy'),
    AvatarAsset(apiValue: 'shavedSides', label: 'Shaved Sides'),
    AvatarAsset(apiValue: 'shortCurly', label: 'Short Curly'),
    AvatarAsset(apiValue: 'shortRound', label: 'Short Round'),
    AvatarAsset(apiValue: 'shortWaved', label: 'Short Waved'),
    AvatarAsset(apiValue: 'sides', label: 'Sides'),
    AvatarAsset(apiValue: 'straight01', label: 'Straight 01'),
    AvatarAsset(apiValue: 'straight02', label: 'Straight 02'),
    AvatarAsset(apiValue: 'straightAndStrand', label: 'Stranded'),
    AvatarAsset(apiValue: 'theCaesar', label: 'Caesar'),
    AvatarAsset(apiValue: 'theCaesarAndSidePart', label: 'Caesar Side'),
    AvatarAsset(apiValue: 'turban', label: 'Turban', coinPrice: 30),
    AvatarAsset(apiValue: 'cyber_beanie_01', label: 'Cyberpunk Neon Beanie', coinPrice: 220),
    AvatarAsset(apiValue: 'winterHat1', label: 'Beanie 01', coinPrice: 50),
    AvatarAsset(apiValue: 'winterHat02', label: 'Beanie 02', coinPrice: 50),
    AvatarAsset(apiValue: 'winterHat03', label: 'Beanie 03', coinPrice: 50),
    AvatarAsset(apiValue: 'winterHat04', label: 'Beanie 04', coinPrice: 50),
  ];

  static const List<AvatarAsset> clothing = [
    AvatarAsset(apiValue: 'cyber_hoodie_01', label: 'Neon Cyber-Hoodie', coinPrice: 200),
    AvatarAsset(apiValue: 'hoodie', label: 'Hoodie'),
    AvatarAsset(apiValue: 'blazerAndShirt', label: 'Blazer', isPremium: true, isProExclusive: true),
    AvatarAsset(apiValue: 'blazerAndSweater', label: 'Blazer Sweater', isPremium: true, isProExclusive: true),
    AvatarAsset(apiValue: 'collarAndSweater', label: 'Shirt & Sweater'),
    AvatarAsset(apiValue: 'graphicShirt', label: 'Graphic T', coinPrice: 40),
    AvatarAsset(apiValue: 'overall', label: 'Overall', coinPrice: 40),
    AvatarAsset(apiValue: 'shirtCrewNeck', label: 'Crew Neck'),
    AvatarAsset(apiValue: 'shirtScoopNeck', label: 'Scoop Neck'),
    AvatarAsset(apiValue: 'shirtVNeck', label: 'V-Neck'),
  ];

  static const List<AvatarAsset> accessories = [
    AvatarAsset(apiValue: 'blank', label: 'None'),
    AvatarAsset(apiValue: 'cyberpunk_glasses_01', label: 'Cyberpunk Glasses', coinPrice: 250),
    AvatarAsset(apiValue: 'kurt', label: 'Kurt'),
    AvatarAsset(apiValue: 'prescription01', label: 'Glasses 01'),
    AvatarAsset(apiValue: 'prescription02', label: 'Glasses 02'),
    AvatarAsset(apiValue: 'round', label: 'Round', coinPrice: 25),
    AvatarAsset(apiValue: 'sunglasses', label: 'Sunglasses', isPremium: true, isProExclusive: true),
    AvatarAsset(apiValue: 'wayfarers', label: 'Wayfarers', coinPrice: 25),
    AvatarAsset(apiValue: 'eyepatch', label: 'Eyepatch', isPremium: true, isProExclusive: true),
  ];

  static const List<AvatarAsset> eyes = [
    AvatarAsset(apiValue: 'default', label: 'Normal'),
    AvatarAsset(apiValue: 'closed', label: 'Closed'),
    AvatarAsset(apiValue: 'cry', label: 'Cry'),
    AvatarAsset(apiValue: 'eyeRoll', label: 'Roll'),
    AvatarAsset(apiValue: 'happy', label: 'Happy'),
    AvatarAsset(apiValue: 'hearts', label: 'Hearts', isPremium: true, isProExclusive: true),
    AvatarAsset(apiValue: 'side', label: 'Side'),
    AvatarAsset(apiValue: 'squint', label: 'Squint'),
    AvatarAsset(apiValue: 'surprised', label: 'Surprised'),
    AvatarAsset(apiValue: 'wink', label: 'Wink'),
    AvatarAsset(apiValue: 'winkWacky', label: 'Wacky', coinPrice: 35),
    AvatarAsset(apiValue: 'xDizzy', label: 'Dizzy', coinPrice: 35),
  ];

  static const List<AvatarAsset> eyebrows = [
    AvatarAsset(apiValue: 'default', label: 'Normal'),
    AvatarAsset(apiValue: 'angry', label: 'Angry'),
    AvatarAsset(apiValue: 'angryNatural', label: 'Angry Nat'),
    AvatarAsset(apiValue: 'defaultNatural', label: 'Natural'),
    AvatarAsset(apiValue: 'flatNatural', label: 'Flat'),
    AvatarAsset(apiValue: 'frownNatural', label: 'Frown'),
    AvatarAsset(apiValue: 'raisedExcited', label: 'Raised'),
    AvatarAsset(apiValue: 'raisedExcitedNatural', label: 'Raised Nat'),
    AvatarAsset(apiValue: 'sadConcerned', label: 'Concerned'),
    AvatarAsset(apiValue: 'sadConcernedNatural', label: 'Concerned Nat'),
    AvatarAsset(apiValue: 'unibrowNatural', label: 'Unibrow'),
    AvatarAsset(apiValue: 'upDown', label: 'Up Down'),
    AvatarAsset(apiValue: 'upDownNatural', label: 'Up Down Nat'),
  ];

  static const List<AvatarAsset> mouths = [
    AvatarAsset(apiValue: 'default', label: 'Normal'),
    AvatarAsset(apiValue: 'concerned', label: 'Concerned'),
    AvatarAsset(apiValue: 'disbelief', label: 'Huh?'),
    AvatarAsset(apiValue: 'eating', label: 'Eating'),
    AvatarAsset(apiValue: 'grimace', label: 'Grimace'),
    AvatarAsset(apiValue: 'sad', label: 'Sad'),
    AvatarAsset(apiValue: 'screamOpen', label: 'Scream'),
    AvatarAsset(apiValue: 'serious', label: 'Serious'),
    AvatarAsset(apiValue: 'smile', label: 'Smile'),
    AvatarAsset(apiValue: 'twinkle', label: 'Twinkle'),
    AvatarAsset(apiValue: 'vomit', label: 'Vomit'),
  ];

  static const List<AvatarAsset> facialHair = [
    AvatarAsset(apiValue: 'blank', label: 'None'),
    AvatarAsset(apiValue: 'beardLight', label: 'Light Beard'),
    AvatarAsset(apiValue: 'beardMajestic', label: 'Majestic', isPremium: true, isProExclusive: true),
    AvatarAsset(apiValue: 'beardMedium', label: 'Medium Beard'),
    AvatarAsset(apiValue: 'moustacheFancy', label: 'Fancy', coinPrice: 40),
    AvatarAsset(apiValue: 'moustacheMagnum', label: 'Magnum', coinPrice: 40),
  ];

  // Hex Colors (DiceBear specifically needs these strings)
  static const List<String> skinColors = ['edb98a', 'd08b5b', '614335', 'f8d25c', 'ffdbac'];
  static const List<String> hairColors = ['2c1b18', '4a312c', '724133', 'a55728', 'b58143', 'd6b370', 'f59797', 'ecdcbf'];
  static const List<String> facialHairColors = ['2c1b18', '4a312c', '724133', 'a55728', 'b58143', 'c93305', 'd6b370', 'e8e1e1', 'ecdcbf', 'f59797'];
  static const List<String> clothingColors = ['262e33', '65c9ff', '5199e4', '25557c', 'e6e6e6', '929598', '3c4f5c', 'b1e2ff', 'ff5c5c', 'ffafb9', 'ffffb1', 'ff9933'];
  static const List<String> accessoriesColors = ['3c4f5c', '65c9ff', '262e33', '5199e4', '25557c', '929598', 'a7ffc4', 'b1e2ff', 'e6e6e6', 'ff5c5c', 'ff488e', 'ffafb9', 'ffdeb5', 'ffffb1', 'ffffff'];
}
