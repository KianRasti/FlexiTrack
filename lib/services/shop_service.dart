import 'dart:developer' as developer;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/shop_item.dart';

/// Handles all server-driven shop operations via Supabase.
/// All coin deductions and purchase records go through the server-side
/// `purchase_shop_item` RPC to ensure they cannot be spoofed client-side.
class ShopService {
  static final ShopService _instance = ShopService._internal();
  factory ShopService() => _instance;
  ShopService._internal();

  final _client = Supabase.instance.client;

  String? get _userId => _client.auth.currentUser?.id;

  // ── Catalog ──────────────────────────────────────────────────────────────

  /// Fetches the full server-side shop catalog from the `shop_items` table.
  /// Returns an empty list on error (graceful degradation to local-only mode).
  Future<List<ShopItem>> fetchShopItems() async {
    try {
      final response = await _client
          .from('shop_items')
          .select()
          .order('asset_category')
          .order('name');
      return (response as List).map((json) => ShopItem.fromJson(json)).toList();
    } catch (e) {
      developer.log('ShopService.fetchShopItems error: $e', name: 'ShopService');
      return [];
    }
  }

  // ── User Purchases ────────────────────────────────────────────────────────

  /// Returns the set of `asset_variant_id` strings the current user has
  /// already purchased (joined through shop_items for the variant ID).
  Future<Set<String>> fetchUserPurchasedVariantIds() async {
    final userId = _userId;
    if (userId == null) return {};
    try {
      final response = await _client
          .from('user_purchases')
          .select('item_id, shop_items(asset_variant_id)')
          .eq('user_id', userId);

      final Set<String> variantIds = {};
      for (final row in (response as List)) {
        final shopItem = row['shop_items'];
        if (shopItem != null) {
          final variantId = shopItem['asset_variant_id'] as String?;
          if (variantId != null) variantIds.add(variantId);
        }
      }
      return variantIds;
    } catch (e) {
      developer.log('ShopService.fetchUserPurchasedVariantIds error: $e', name: 'ShopService');
      return {};
    }
  }

  // ── Purchase (Server-Validated RPC) ──────────────────────────────────────

  /// Calls the `purchase_shop_item` Postgres RPC to atomically:
  /// 1. Validate the user has enough coins
  /// 2. Deduct coins from profiles
  /// 3. Insert a row into user_purchases
  ///
  /// Throws a descriptive [ShopPurchaseException] on failure.
  Future<void> purchaseItem(String shopItemId) async {
    try {
      await _client.rpc('purchase_shop_item', params: {
        'target_item_id': shopItemId,
      });
      developer.log('ShopService: Purchase successful for item $shopItemId', name: 'ShopService');
    } on PostgrestException catch (e) {
      developer.log('ShopService.purchaseItem RPC error: ${e.message}', name: 'ShopService');
      throw ShopPurchaseException(_mapRpcError(e.message));
    } catch (e) {
      developer.log('ShopService.purchaseItem unknown error: $e', name: 'ShopService');
      throw ShopPurchaseException('Purchase failed. Please try again.');
    }
  }

  // ── Equip ─────────────────────────────────────────────────────────────────

  /// Updates `profiles.equipped_icon_id` to record which variant the user
  /// has actively equipped as their PFP badge.
  Future<void> equipItem(String variantId) async {
    final userId = _userId;
    if (userId == null) return;
    try {
      await _client
          .from('profiles')
          .update({'equipped_icon_id': variantId})
          .eq('id', userId);
    } catch (e) {
      developer.log('ShopService.equipItem error: $e', name: 'ShopService');
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  String _mapRpcError(String? message) {
    if (message == null) return 'Purchase failed.';
    if (message.contains('Insufficient coin balance')) {
      return 'Not enough coins to unlock this item.';
    }
    if (message.contains('already unlocked')) {
      return 'You already own this item.';
    }
    if (message.contains('does not exist')) {
      return 'Item not found in shop.';
    }
    if (message.contains('User profile not found')) {
      return 'Profile not loaded. Please sign in again.';
    }
    return message;
  }
}

/// Thrown by [ShopService.purchaseItem] when the server rejects a purchase.
class ShopPurchaseException implements Exception {
  final String message;
  const ShopPurchaseException(this.message);

  @override
  String toString() => message;
}
