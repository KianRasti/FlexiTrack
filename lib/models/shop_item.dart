/// Represents a single purchasable cosmetic asset in the server-driven shop catalog.
/// Maps 1-to-1 to a row in the Supabase `shop_items` table.
class ShopItem {
  final String id;
  final String assetCategory; // 'top', 'clothing', 'accessories', 'eyes', 'eyebrows', 'mouth', 'facialHair'
  final String assetVariantId; // The DiceBear apiValue, e.g. 'winterHat1'
  final String name; // Display name, e.g. 'Beanie 01'
  final int priceCoins;
  final bool isProExclusive;
  final DateTime createdAt;

  // Custom SVG Asset Properties
  final bool isCustom;
  final String? customSvgUrl;
  final int layerPriority;

  const ShopItem({
    required this.id,
    required this.assetCategory,
    required this.assetVariantId,
    required this.name,
    required this.priceCoins,
    required this.isProExclusive,
    required this.createdAt,
    this.isCustom = false,
    this.customSvgUrl,
    this.layerPriority = 2,
  });

  factory ShopItem.fromJson(Map<String, dynamic> json) {
    return ShopItem(
      id: json['id'] as String,
      assetCategory: json['asset_category'] as String,
      assetVariantId: json['asset_variant_id'] as String,
      name: json['name'] as String,
      priceCoins: (json['price_coins'] as int?) ?? 0,
      isProExclusive: (json['is_pro_exclusive'] as bool?) ?? false,
      createdAt: DateTime.parse(json['created_at'] as String),
      isCustom: (json['is_custom'] as bool?) ?? false,
      customSvgUrl: json['custom_svg_url'] as String?,
      layerPriority: (json['layer_priority'] as int?) ?? 2,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'asset_category': assetCategory,
        'asset_variant_id': assetVariantId,
        'name': name,
        'price_coins': priceCoins,
        'is_pro_exclusive': isProExclusive,
        'created_at': createdAt.toIso8601String(),
        'is_custom': isCustom,
        'custom_svg_url': customSvgUrl,
        'layer_priority': layerPriority,
      };

  bool get isFree => priceCoins == 0 && !isProExclusive;
}
