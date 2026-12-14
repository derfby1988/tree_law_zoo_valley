import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/daily_coupon_share_token_model.dart';
import '../models/pos_discount_model.dart';

class PosDiscountService {
  static final _client = Supabase.instance.client;

  static Map<String, dynamic> _targetingRule(PosDiscount discount) {
    return discount.targetingRule;
  }

  static bool _isDailyGroupCoupon(PosDiscount discount) {
    final rule = _targetingRule(discount);
    return rule['daily_unified_enabled'] == true &&
        (rule['coupon_audience'] ?? 'individual').toString() == 'group';
  }

  static Future<DailyCouponShareToken?> _getActiveDailyShareToken(
    String discountId,
  ) async {
    try {
      final response = await _client.rpc(
        'get_active_daily_coupon_share_token',
        params: {'p_discount_id': discountId},
      );

      if (response == null) return null;
      if (response is Map) {
        final map = Map<String, dynamic>.from(response);
        if ((map['id']?.toString() ?? '').isEmpty &&
            (map['share_token']?.toString() ?? '').isEmpty) {
          return null;
        }
        return DailyCouponShareToken.fromMap(map);
      }
      if (response is List && response.isNotEmpty && response.first is Map) {
        final map = Map<String, dynamic>.from(response.first as Map);
        if ((map['id']?.toString() ?? '').isEmpty &&
            (map['share_token']?.toString() ?? '').isEmpty) {
          return null;
        }
        return DailyCouponShareToken.fromMap(map);
      }
      return null;
    } catch (e) {
      debugPrint('Error _getActiveDailyShareToken: $e');
      return null;
    }
  }

  static Future<int> _countDiscountUsageForCustomer({
    required String discountId,
    required String customerId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      var query = _client
          .from('pos_order_discounts')
          .select('discount_id, applied_at, pos_orders!inner(customer_id)')
          .eq('discount_id', discountId)
          .eq('pos_orders.customer_id', customerId);

      if (startDate != null) {
        query = query.gte('applied_at', startDate.toIso8601String());
      }
      if (endDate != null) {
        query = query.lte('applied_at', endDate.toIso8601String());
      }

      final response = await query;
      return (response as List).length;
    } catch (e) {
      debugPrint('Error _countDiscountUsageForCustomer: $e');
      return 0;
    }
  }

  static Future<bool> _consumeActiveDailyShareToken({
    required String discountId,
    String? customerId,
    String? channel,
  }) async {
    try {
      final token = await _getActiveDailyShareToken(discountId);
      if (token == null) return false;
      if (!token.isActive || token.remainingUses <= 0) return false;

      final response = await _client.rpc(
        'consume_daily_coupon_share_token',
        params: {
          'p_share_token': token.shareToken,
          'p_member_identifier': customerId,
          'p_channel': channel,
          'p_metadata': {'source': 'pos_discount_usage'},
        },
      );

      return response != null;
    } catch (e) {
      debugPrint('Error _consumeActiveDailyShareToken: $e');
      return false;
    }
  }

  // =============================================
  // Discount Management
  // =============================================

  static Future<List<PosDiscount>> getActiveDiscounts() async {
    try {
      final now = DateTime.now().toIso8601String();
      final response = await _client
          .from('pos_discounts')
          .select()
          .eq('is_active', true)
          .or('start_at.is.null,start_at.lte.$now')
          .or('end_at.is.null,end_at.gte.$now');

      return (response as List)
          .map((item) => PosDiscount.fromMap(Map<String, dynamic>.from(item)))
          .toList();
    } catch (e) {
      debugPrint('Error getActiveDiscounts: $e');
      return [];
    }
  }

  static Future<List<PosDiscount>> getAllDiscounts() async {
    try {
      final response = await _client
          .from('pos_discounts')
          .select()
          .order('created_at', ascending: false);

      return (response as List)
          .map((item) => PosDiscount.fromMap(Map<String, dynamic>.from(item)))
          .toList();
    } catch (e) {
      debugPrint('Error getAllDiscounts: $e');
      return [];
    }
  }

  static Future<List<PosDiscount>> getDiscountsByScope(String scope) async {
    try {
      final response = await _client
          .from('pos_discounts')
          .select()
          .eq('scope', scope)
          .eq('is_active', true);

      return (response as List)
          .map((item) => PosDiscount.fromMap(Map<String, dynamic>.from(item)))
          .toList();
    } catch (e) {
      debugPrint('Error getDiscountsByScope: $e');
      return [];
    }
  }

  /// ดึงคูปองที่แสดงในแถบคูปอง (หน้าคูปอง & โปรโมชัน)
  static Future<List<PosDiscount>> getVisibleCouponsForCouponTab({
    String? userGroupId,
  }) async {
    try {
      final response = await _client
          .from('pos_discounts')
          .select()
          .eq('show_in_coupon_tab', true)
          .eq('is_active', true)
          .or(
            'start_at.is.null,start_at.lte.${DateTime.now().toIso8601String()}',
          )
          .or('end_at.is.null,end_at.gte.${DateTime.now().toIso8601String()}')
          .order('name');

      var coupons = (response as List)
          .map((item) => PosDiscount.fromMap(Map<String, dynamic>.from(item)))
          .toList();

      // Filter by user group if provided
      if (userGroupId != null) {
        coupons = coupons.where((c) {
          if (c.customerGroupId == null) return true;
          return c.customerGroupId == userGroupId;
        }).toList();
      }

      return coupons;
    } catch (e) {
      debugPrint('Error getVisibleCouponsForCouponTab: $e');
      return [];
    }
  }

  /// ดึงคูปองที่แสดงใน POS (หน้าขาย)
  static Future<List<PosDiscount>> getVisibleCouponsForPOS({
    String? userGroupId,
  }) async {
    try {
      final response = await _client
          .from('pos_discounts')
          .select()
          .eq('show_in_pos_discount_dialog', true)
          .eq('is_active', true)
          .or(
            'start_at.is.null,start_at.lte.${DateTime.now().toIso8601String()}',
          )
          .or('end_at.is.null,end_at.gte.${DateTime.now().toIso8601String()}')
          .order('name');

      var coupons = (response as List)
          .map((item) => PosDiscount.fromMap(Map<String, dynamic>.from(item)))
          .toList();

      // Filter by user group if provided
      if (userGroupId != null) {
        coupons = coupons.where((c) {
          if (c.customerGroupId == null) return true;
          return c.customerGroupId == userGroupId;
        }).toList();
      }

      return coupons;
    } catch (e) {
      debugPrint('Error getVisibleCouponsForPOS: $e');
      return [];
    }
  }

  static Future<PosDiscount?> getDiscountById(String id) async {
    try {
      final response = await _client
          .from('pos_discounts')
          .select()
          .eq('id', id)
          .maybeSingle();

      if (response == null) return null;
      return PosDiscount.fromMap(Map<String, dynamic>.from(response));
    } catch (e) {
      debugPrint('Error getDiscountById: $e');
      return null;
    }
  }

  static Future<PosDiscount?> addDiscount({
    required String name,
    String? description,
    required String discountType,
    required String scope,
    required double value,
    double? maxDiscount,
    double? minAmount,
    bool stackable = false,
    bool isActive = true,
    int priority = 0,
    List<String> applicableCategoryIds = const [],
    List<String> applicableProductIds = const [],
    String? customerGroupId,
    String? couponCode,
    int? usageLimit,
    int? usageLimitPerCustomer,
    int? usageLimitPerDay,
    int usageLimitPerOrder = 1,
    String targetingMode = 'manual',
    Map<String, dynamic> targetingRule = const {},
    bool requireInStock = false,
    bool requireSufficientIngredients = false,
    bool includePendingProcurement = false,
    String lifecycleStatus = 'active',
    List<String> applicableChannels = const [],
    bool showInCouponTab = false,
    bool showInPosDiscountDialog = false,
    DateTime? startAt,
    DateTime? endAt,
  }) async {
    try {
      final payload = {
        'name': name,
        'description': description,
        'discount_type': discountType,
        'scope': scope,
        'value': value,
        'max_discount': maxDiscount,
        'min_amount': minAmount,
        'stackable': stackable,
        'priority': priority,
        'applicable_category_ids': applicableCategoryIds,
        'applicable_product_ids': applicableProductIds,
        'customer_group_id': customerGroupId,
        'coupon_code': couponCode,
        'usage_limit': usageLimit,
        'usage_limit_per_customer': usageLimitPerCustomer,
        'usage_limit_per_day': usageLimitPerDay,
        'usage_limit_per_order': usageLimitPerOrder,
        'targeting_mode': targetingMode,
        'targeting_rule': targetingRule,
        'require_in_stock': requireInStock,
        'require_sufficient_ingredients': requireSufficientIngredients,
        'include_pending_procurement': includePendingProcurement,
        'lifecycle_status': lifecycleStatus,
        'applicable_channels': applicableChannels,
        'show_in_coupon_tab': showInCouponTab,
        'show_in_pos_discount_dialog': showInPosDiscountDialog,
        'start_at': startAt?.toIso8601String(),
        'end_at': endAt?.toIso8601String(),
        'is_active': isActive,
      };

      final response = await _client
          .from('pos_discounts')
          .insert(payload)
          .select()
          .single();

      return PosDiscount.fromMap(Map<String, dynamic>.from(response));
    } catch (e) {
      debugPrint('Error addDiscount: $e');
      return null;
    }
  }

  static Future<PosDiscount?> updateDiscount({
    required String id,
    String? name,
    String? description,
    String? discountType,
    String? scope,
    double? value,
    double? maxDiscount,
    double? minAmount,
    bool? stackable,
    bool? isActive,
    int? priority,
    List<String>? applicableCategoryIds,
    List<String>? applicableProductIds,
    String? customerGroupId,
    String? couponCode,
    int? usageLimit,
    int? usageLimitPerCustomer,
    int? usageLimitPerDay,
    int? usageLimitPerOrder,
    String? targetingMode,
    Map<String, dynamic>? targetingRule,
    bool? requireInStock,
    bool? requireSufficientIngredients,
    bool? includePendingProcurement,
    String? lifecycleStatus,
    List<String>? applicableChannels,
    bool? showInCouponTab,
    bool? showInPosDiscountDialog,
    DateTime? startAt,
    DateTime? endAt,
  }) async {
    try {
      final payload = <String, dynamic>{};
      if (name != null) payload['name'] = name;
      if (description != null) payload['description'] = description;
      if (discountType != null) payload['discount_type'] = discountType;
      if (scope != null) payload['scope'] = scope;
      if (value != null) payload['value'] = value;
      if (maxDiscount != null) payload['max_discount'] = maxDiscount;
      if (minAmount != null) payload['min_amount'] = minAmount;
      if (stackable != null) payload['stackable'] = stackable;
      if (isActive != null) payload['is_active'] = isActive;
      if (priority != null) payload['priority'] = priority;
      if (applicableCategoryIds != null)
        payload['applicable_category_ids'] = applicableCategoryIds;
      if (applicableProductIds != null)
        payload['applicable_product_ids'] = applicableProductIds;
      if (customerGroupId != null)
        payload['customer_group_id'] = customerGroupId;
      if (couponCode != null) payload['coupon_code'] = couponCode;
      if (usageLimit != null) payload['usage_limit'] = usageLimit;
      if (usageLimitPerCustomer != null)
        payload['usage_limit_per_customer'] = usageLimitPerCustomer;
      if (usageLimitPerDay != null)
        payload['usage_limit_per_day'] = usageLimitPerDay;
      if (usageLimitPerOrder != null)
        payload['usage_limit_per_order'] = usageLimitPerOrder;
      if (targetingMode != null) payload['targeting_mode'] = targetingMode;
      if (targetingRule != null) payload['targeting_rule'] = targetingRule;
      if (requireInStock != null) payload['require_in_stock'] = requireInStock;
      if (requireSufficientIngredients != null)
        payload['require_sufficient_ingredients'] =
            requireSufficientIngredients;
      if (includePendingProcurement != null)
        payload['include_pending_procurement'] = includePendingProcurement;
      if (lifecycleStatus != null)
        payload['lifecycle_status'] = lifecycleStatus;
      if (applicableChannels != null)
        payload['applicable_channels'] = applicableChannels;
      if (showInCouponTab != null)
        payload['show_in_coupon_tab'] = showInCouponTab;
      if (showInPosDiscountDialog != null)
        payload['show_in_pos_discount_dialog'] = showInPosDiscountDialog;
      if (startAt != null) payload['start_at'] = startAt.toIso8601String();
      if (endAt != null) payload['end_at'] = endAt.toIso8601String();

      final response = await _client
          .from('pos_discounts')
          .update(payload)
          .eq('id', id)
          .select()
          .single();

      return PosDiscount.fromMap(Map<String, dynamic>.from(response));
    } catch (e) {
      debugPrint('Error updateDiscount: $e');
      return null;
    }
  }

  static Future<bool> deactivateDiscount(String id) async {
    try {
      await _client
          .from('pos_discounts')
          .update({'is_active': false})
          .eq('id', id);
      return true;
    } catch (e) {
      debugPrint('Error deactivateDiscount: $e');
      return false;
    }
  }

  // =============================================
  // Order Discounts
  // =============================================

  static Future<List<Map<String, dynamic>>> getOrderDiscounts(
    String orderId,
  ) async {
    try {
      final response = await _client
          .from('pos_order_discounts')
          .select('*, pos_discounts(*)')
          .eq('order_id', orderId);

      return (response as List)
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } catch (e) {
      debugPrint('Error getOrderDiscounts: $e');
      return [];
    }
  }

  static Future<bool> applyDiscountToOrder({
    required String orderId,
    required String discountId,
    required double discountAmount,
  }) async {
    try {
      await _client.from('pos_order_discounts').insert({
        'order_id': orderId,
        'discount_id': discountId,
        'discount_amount': discountAmount,
      });
      return true;
    } catch (e) {
      debugPrint('Error applyDiscountToOrder: $e');
      return false;
    }
  }

  static Future<bool> removeDiscountFromOrder(
    String orderId,
    String discountId,
  ) async {
    try {
      await _client
          .from('pos_order_discounts')
          .delete()
          .eq('order_id', orderId)
          .eq('discount_id', discountId);
      return true;
    } catch (e) {
      debugPrint('Error removeDiscountFromOrder: $e');
      return false;
    }
  }

  static Future<bool> deleteDiscount(String id) async {
    try {
      await _client.from('pos_discounts').delete().eq('id', id);
      return true;
    } catch (e) {
      debugPrint('Error deleteDiscount: $e');
      return false;
    }
  }

  // =============================================
  // Coupon Code Validation
  // =============================================

  /// Validate coupon code and return discount if valid
  static Future<PosDiscount?> validateCouponCode({
    required String couponCode,
    required double orderAmount,
    String? customerId,
    String channel = 'pos',
  }) async {
    try {
      customerId = customerId?.trim();

      // Find discount by coupon code
      final response = await _client
          .from('pos_discounts')
          .select()
          .eq('coupon_code', couponCode)
          .maybeSingle();

      if (response == null) {
        debugPrint('Coupon code not found: $couponCode');
        return null;
      }

      final discount = PosDiscount.fromMap(Map<String, dynamic>.from(response));

      // Validate lifecycle status
      if (discount.lifecycleStatus == 'draft') {
        debugPrint('Coupon is in draft status');
        return null;
      }
      if (discount.lifecycleStatus == 'paused') {
        debugPrint('Coupon is paused');
        return null;
      }
      if (discount.lifecycleStatus == 'archived') {
        debugPrint('Coupon is archived');
        return null;
      }

      // Validate active status
      if (!discount.isActive) {
        debugPrint('Coupon is not active');
        return null;
      }

      // Validate date/time
      if (discount.startAt != null &&
          DateTime.now().isBefore(discount.startAt!)) {
        debugPrint('Coupon not yet started');
        return null;
      }
      if (discount.endAt != null && DateTime.now().isAfter(discount.endAt!)) {
        debugPrint('Coupon has expired');
        return null;
      }

      // Validate minimum amount
      if (discount.minAmount != null && orderAmount < discount.minAmount!) {
        debugPrint(
          'Order amount below minimum: $orderAmount < ${discount.minAmount}',
        );
        return null;
      }

      // Validate usage limit
      if (discount.usageLimit != null &&
          discount.usedCount >= discount.usageLimit!) {
        debugPrint(
          'Usage limit reached: ${discount.usedCount}/${discount.usageLimit}',
        );
        return null;
      }

      final isDailyGroupCoupon = _isDailyGroupCoupon(discount);
      if (isDailyGroupCoupon) {
        if (customerId == null || customerId.isEmpty) {
          debugPrint('Daily group coupon requires customer context');
          return null;
        }

        final activeShareToken = await _getActiveDailyShareToken(discount.id);
        if (activeShareToken == null ||
            !activeShareToken.isActive ||
            activeShareToken.remainingUses <= 0) {
          debugPrint('Daily group coupon share token exhausted or missing');
          return null;
        }

        final customerUsage = await _countDiscountUsageForCustomer(
          discountId: discount.id,
          customerId: customerId,
        );
        if (customerUsage > 0) {
          debugPrint(
            'Customer already used this daily group coupon: $customerId',
          );
          return null;
        }
      } else {
        if (discount.usageLimitPerCustomer != null &&
            customerId != null &&
            customerId.isNotEmpty) {
          final customerUsage = await _countDiscountUsageForCustomer(
            discountId: discount.id,
            customerId: customerId,
          );
          if (customerUsage >= discount.usageLimitPerCustomer!) {
            debugPrint(
              'Per-customer usage limit reached: $customerUsage/${discount.usageLimitPerCustomer}',
            );
            return null;
          }
        }

        if (discount.usageLimitPerDay != null &&
            discount.usageLimitPerDay! > 0) {
          final startOfDay = DateTime(
            DateTime.now().year,
            DateTime.now().month,
            DateTime.now().day,
          );
          final endOfDay = startOfDay.add(const Duration(days: 1));
          final dailyUsage = await _countDiscountUsageForCustomer(
            discountId: discount.id,
            customerId: customerId ?? '',
            startDate: startOfDay,
            endDate: endOfDay,
          );

          if (dailyUsage >= discount.usageLimitPerDay!) {
            debugPrint(
              'Per-day usage limit reached: $dailyUsage/${discount.usageLimitPerDay}',
            );
            return null;
          }
        }
      }

      // Validate channel
      if (discount.applicableChannels.isNotEmpty &&
          !discount.applicableChannels.contains(channel)) {
        debugPrint('Channel not allowed: $channel');
        return null;
      }

      // TODO: Validate per-customer limit (needs usage history query)
      // TODO: Validate per-day limit (needs usage history query)

      return discount;
    } catch (e) {
      debugPrint('Error validateCouponCode: $e');
      return null;
    }
  }

  // =============================================
  // Usage Logging
  // =============================================

  /// Record discount usage for an order
  static Future<bool> recordDiscountUsage({
    required String orderId,
    required String discountId,
    required double discountAmount,
    required String appliedBy,
    String? customerId,
    String? orderLineId,
    String? promotionId,
    String? couponCode,
    String discountName = '',
    String discountType = 'fixed',
    double discountValue = 0,
  }) async {
    try {
      final payload = {
        'order_id': orderId,
        'discount_id': discountId,
        'discount_amount': discountAmount,
        'applied_by': appliedBy,
        'applied_at': DateTime.now().toIso8601String(),
        'order_line_id': orderLineId,
        'promotion_id': promotionId,
        'coupon_code': couponCode,
        'discount_name': discountName,
        'discount_type': discountType,
        'discount_value': discountValue,
      };

      await _client.from('pos_order_discounts').insert(payload);

      // Increment used_count on the discount
      await _client.rpc(
        'increment_discount_usage',
        params: {'p_discount_id': discountId},
      );

      final discountResponse = await getDiscountById(discountId);
      if (discountResponse != null && _isDailyGroupCoupon(discountResponse)) {
        final consumed = await _consumeActiveDailyShareToken(
          discountId: discountId,
          customerId: customerId,
          channel: 'pos',
        );
        if (!consumed) {
          debugPrint(
            'Daily group share token was not consumed for discount $discountId',
          );
        }
      }

      return true;
    } catch (e) {
      debugPrint('Error recordDiscountUsage: $e');
      return false;
    }
  }

  /// Get usage statistics for a discount
  static Future<Map<String, dynamic>> getDiscountUsageStats(
    String discountId,
  ) async {
    try {
      final response = await _client
          .from('pos_order_discounts')
          .select()
          .eq('discount_id', discountId);

      final usages = (response as List)
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      final totalUses = usages.length;
      final totalDiscountAmount = usages.fold<double>(
        0,
        (sum, u) => sum + ((u['discount_amount'] ?? 0) as num).toDouble(),
      );

      // Get unique customers
      final customerIds = usages
          .where((u) => u['order'] != null && u['order']['customer_id'] != null)
          .map((u) => u['order']['customer_id'])
          .toSet();

      return {
        'total_uses': totalUses,
        'total_discount_amount': totalDiscountAmount,
        'unique_customers': customerIds.length,
        'last_used_at': usages.isNotEmpty ? usages.last['applied_at'] : null,
      };
    } catch (e) {
      debugPrint('Error getDiscountUsageStats: $e');
      return {
        'total_uses': 0,
        'total_discount_amount': 0.0,
        'unique_customers': 0,
        'last_used_at': null,
      };
    }
  }

  // =============================================
  // Phase 7: Analytics Methods
  // =============================================

  /// Get analytics summary for dashboard cards
  static Future<Map<String, dynamic>> getAnalyticsSummary({
    DateTime? startDate,
    DateTime? endDate,
    String? discountId,
    String? promotionId,
  }) async {
    try {
      // Use basic query to get summary data
      var query = _client.from('pos_order_discounts').select('''
            id,
            discount_id,
            promotion_id,
            discount_name,
            discount_amount,
            applied_at,
            order_id,
            pos_orders(
              id,
              order_number,
              customer_id,
              net_total,
              grand_total
            )
          ''');

      // Apply date filters
      if (startDate != null) {
        query = query.gte('applied_at', startDate.toIso8601String());
      }
      if (endDate != null) {
        query = query.lte('applied_at', endDate.toIso8601String());
      }
      if (discountId != null) {
        query = query.eq('discount_id', discountId);
      }
      if (promotionId != null) {
        query = query.eq('promotion_id', promotionId);
      }

      final response = await query;
      final discounts = (response as List)
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      // Calculate summary
      final totalUsage = discounts.length;
      final totalDiscount = discounts.fold<double>(
        0,
        (sum, d) => sum + ((d['discount_amount'] ?? 0) as num).toDouble(),
      );

      final orderMap = <String, Map<String, dynamic>>{};
      final customerSet = <String>{};
      final dailyTrendMap = <String, Map<String, dynamic>>{};

      for (final d in discounts) {
        final orderId = d['order_id']?.toString() ?? '';
        if (orderId.isNotEmpty) {
          final orderData = d['pos_orders'] as Map<String, dynamic>?;
          if (orderData != null) {
            orderMap[orderId] = orderData;
            final custId = orderData['customer_id']?.toString();
            if (custId != null && custId.isNotEmpty) {
              customerSet.add(custId);
            }
          } else {
            orderMap[orderId] = {'id': orderId};
          }
        }

        // Daily trend calculation
        final appliedAtStr = d['applied_at']?.toString();
        if (appliedAtStr != null) {
          final dt = DateTime.tryParse(appliedAtStr);
          if (dt != null) {
            final dateKey =
                '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
            final existing = dailyTrendMap.putIfAbsent(
              dateKey,
              () => {
                'date': dateKey,
                'count': 0,
                'discount': 0.0,
                'coupon_count': 0,
                'promo_count': 0,
              },
            );
            existing['count'] = (existing['count'] as int) + 1;
            existing['discount'] =
                (existing['discount'] as double) +
                ((d['discount_amount'] ?? 0) as num).toDouble();
            if (d['discount_id'] != null) {
              existing['coupon_count'] = (existing['coupon_count'] as int) + 1;
            } else {
              existing['promo_count'] = (existing['promo_count'] as int) + 1;
            }
          }
        }
      }

      final totalOrders = orderMap.length;
      final totalSalesVolume = orderMap.values.fold<double>(
        0,
        (sum, o) =>
            sum + ((o['net_total'] ?? o['grand_total'] ?? 0) as num).toDouble(),
      );
      final totalCustomers = customerSet.length;
      final avgDiscountPerOrder = totalOrders > 0
          ? (totalDiscount / totalOrders)
          : 0.0;

      final couponUsage = discounts
          .where((d) => d['discount_id'] != null)
          .length;
      final promotionUsage = discounts
          .where((d) => d['promotion_id'] != null)
          .length;
      final couponDiscount = discounts
          .where((d) => d['discount_id'] != null)
          .fold<double>(
            0,
            (sum, d) => sum + ((d['discount_amount'] ?? 0) as num).toDouble(),
          );
      final promotionDiscount = discounts
          .where((d) => d['promotion_id'] != null)
          .fold<double>(
            0,
            (sum, d) => sum + ((d['discount_amount'] ?? 0) as num).toDouble(),
          );

      final sortedDailyTrends = dailyTrendMap.values.toList()
        ..sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));

      return {
        'total_usage': totalUsage,
        'total_discount': totalDiscount,
        'total_orders': totalOrders,
        'total_sales_volume': totalSalesVolume,
        'total_customers': totalCustomers,
        'avg_discount_per_order': avgDiscountPerOrder,
        'coupon_usage': couponUsage,
        'promotion_usage': promotionUsage,
        'coupon_discount': couponDiscount,
        'promotion_discount': promotionDiscount,
        'daily_trends': sortedDailyTrends,
      };
    } catch (e) {
      debugPrint('Error getAnalyticsSummary: $e');
      return {
        'total_usage': 0,
        'total_discount': 0.0,
        'total_orders': 0,
        'total_sales_volume': 0.0,
        'total_customers': 0,
        'avg_discount_per_order': 0.0,
        'coupon_usage': 0,
        'promotion_usage': 0,
        'coupon_discount': 0.0,
        'promotion_discount': 0.0,
        'daily_trends': <Map<String, dynamic>>[],
      };
    }
  }

  /// Get aggregated usage analytics for coupons and promotions
  static Future<List<Map<String, dynamic>>> getUsageAnalytics({
    DateTime? startDate,
    DateTime? endDate,
    String? discountId,
    String? promotionId,
    String? typeFilter, // 'all', 'coupon', 'promotion'
    int limit = 100,
    int offset = 0,
  }) async {
    try {
      var query = _client.from('pos_order_discounts').select('''
            id,
            discount_id,
            promotion_id,
            discount_name,
            discount_type,
            discount_value,
            discount_amount,
            applied_at,
            order_id
          ''');

      if (startDate != null) {
        query = query.gte('applied_at', startDate.toIso8601String());
      }
      if (endDate != null) {
        query = query.lte('applied_at', endDate.toIso8601String());
      }
      if (discountId != null) {
        query = query.eq('discount_id', discountId);
      }
      if (promotionId != null) {
        query = query.eq('promotion_id', promotionId);
      }

      final response = await query.order('applied_at', ascending: false);
      final rawDiscounts = (response as List)
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      // Aggregate by discount/promotion entity
      final Map<String, Map<String, dynamic>> aggregated = {};

      for (final item in rawDiscounts) {
        final isCoupon = item['discount_id'] != null;
        final type = isCoupon ? 'coupon' : 'promotion';

        if (typeFilter != null && typeFilter != 'all' && typeFilter != type) {
          continue;
        }

        final entityId =
            (item['discount_id'] ??
                    item['promotion_id'] ??
                    item['discount_name'] ??
                    'unknown')
                .toString();
        final groupKey = '$type-$entityId';

        if (!aggregated.containsKey(groupKey)) {
          aggregated[groupKey] = {
            'id': entityId,
            'type': type,
            'name':
                item['discount_name'] ??
                (isCoupon ? 'คูปองส่วนลด' : 'โปรโมชั่น'),
            'discount_type': item['discount_type'] ?? 'fixed',
            'discount_value': item['discount_value'] ?? 0,
            'usage_count': 0,
            'total_discount': 0.0,
            'orders': <String>{},
            'first_used': item['applied_at'],
            'last_used': item['applied_at'],
          };
        }

        final agg = aggregated[groupKey]!;
        agg['usage_count'] = (agg['usage_count'] as int) + 1;
        agg['total_discount'] =
            (agg['total_discount'] as double) +
            ((item['discount_amount'] ?? 0) as num).toDouble();
        if (item['order_id'] != null) {
          (agg['orders'] as Set<String>).add(item['order_id'].toString());
        }

        final currentAppliedAt = item['applied_at']?.toString() ?? '';
        final lastUsed = agg['last_used']?.toString() ?? '';
        if (currentAppliedAt.compareTo(lastUsed) > 0) {
          agg['last_used'] = currentAppliedAt;
        }
      }

      final resultList = aggregated.values.map((item) {
        final ordersSet = item['orders'] as Set<String>;
        return {
          'id': item['id'],
          'type': item['type'],
          'name': item['name'],
          'discount_type': item['discount_type'],
          'discount_value': item['discount_value'],
          'usage_count': item['usage_count'],
          'total_discount': item['total_discount'],
          'order_count': ordersSet.length,
          'avg_discount': (item['usage_count'] as int) > 0
              ? (item['total_discount'] as double) /
                    (item['usage_count'] as int)
              : 0.0,
          'last_used': item['last_used'],
          'first_used': item['first_used'],
        };
      }).toList();

      resultList.sort(
        (a, b) =>
            ((b['usage_count'] as int)).compareTo(a['usage_count'] as int),
      );

      if (resultList.length > limit) {
        return resultList.sublist(0, limit);
      }
      return resultList;
    } catch (e) {
      debugPrint('Error getUsageAnalytics: $e');
      return [];
    }
  }

  /// Get order details for a specific discount/promotion
  static Future<List<Map<String, dynamic>>> getOrderDetailsForDiscount({
    String? discountId,
    String? promotionId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      var query = _client.from('pos_order_discounts').select('''
            id,
            discount_id,
            promotion_id,
            discount_name,
            discount_type,
            discount_value,
            discount_amount,
            applied_at,
            applied_by,
            order_id,
            pos_orders(
              id,
              order_number,
              net_total,
              grand_total,
              created_at,
              customer_id,
              pos_customers(
                display_name,
                phone
              )
            )
          ''');

      if (discountId != null) {
        query = query.eq('discount_id', discountId);
      }
      if (promotionId != null) {
        query = query.eq('promotion_id', promotionId);
      }
      if (startDate != null) {
        query = query.gte('applied_at', startDate.toIso8601String());
      }
      if (endDate != null) {
        query = query.lte('applied_at', endDate.toIso8601String());
      }

      final response = await query
          .order('applied_at', ascending: false)
          .limit(100);

      return (response as List).map((item) {
        final data = Map<String, dynamic>.from(item);
        final order = data['pos_orders'] as Map<String, dynamic>?;
        final customer = order?['pos_customers'] as Map<String, dynamic>?;

        data['order_number'] = order?['order_number'] ?? 'N/A';
        data['order_total'] = order?['net_total'] ?? order?['grand_total'] ?? 0;
        data['order_date'] = data['applied_at'] ?? order?['created_at'];
        data['customer_name'] =
            customer?['display_name'] ?? 'ลูกค้าทั่วไป (Walk-in)';
        data['customer_phone'] = customer?['phone'] ?? '-';
        return data;
      }).toList();
    } catch (e) {
      debugPrint('Error getOrderDetailsForDiscount: $e');
      return [];
    }
  }

  /// Get top performing discounts
  static Future<List<Map<String, dynamic>>> getTopPerformingDiscounts({
    String? type, // 'coupon' or 'promotion'
    int limit = 5,
  }) async {
    try {
      final usage = await getUsageAnalytics(typeFilter: type, limit: limit);
      return usage;
    } catch (e) {
      debugPrint('Error getTopPerformingDiscounts: $e');
      return [];
    }
  }

  /// Get customer usage patterns
  static Future<List<Map<String, dynamic>>> getCustomerUsagePatterns({
    String? customerId,
    int limit = 50,
  }) async {
    try {
      var query = _client.from('customer_discount_usage').select();

      if (customerId != null) {
        query = query.eq('customer_id', customerId);
      }

      final response = await query
          .order('total_discount_received', ascending: false)
          .limit(limit);
      return (response as List)
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } catch (e) {
      debugPrint('Error getCustomerUsagePatterns: $e');
      return [];
    }
  }

  // =============================================
  // Coupon Code Application (P5-6c)
  // =============================================

  /// Find discount by coupon code
  static Future<PosDiscount?> getDiscountByCouponCode(String code) async {
    try {
      final response = await _client
          .from('pos_discounts')
          .select()
          .eq('coupon_code', code)
          .eq('is_active', true)
          .maybeSingle();

      if (response == null) return null;
      return PosDiscount.fromMap(Map<String, dynamic>.from(response));
    } catch (e) {
      debugPrint('Error getDiscountByCouponCode: $e');
      return null;
    }
  }

  /// Apply coupon to order (records discount + increments usage)
  static Future<Map<String, dynamic>?> applyCouponToOrder({
    required String orderId,
    required String discountId,
    required double discountAmount,
    String? appliedBy,
  }) async {
    try {
      final discount = await _client
          .from('pos_discounts')
          .select('name, discount_type, value')
          .eq('id', discountId)
          .single();

      final payload = {
        'order_id': orderId,
        'discount_id': discountId,
        'discount_name': discount['name'],
        'discount_type': discount['discount_type'],
        'discount_value': discount['value'],
        'discount_amount': discountAmount,
        if (appliedBy != null) 'applied_by': appliedBy,
      };

      await _client.from('pos_order_discounts').insert(payload);
      await _incrementUsageCount(discountId);

      return {
        'success': true,
        'discount_name': discount['name'],
        'amount': discountAmount,
      };
    } catch (e) {
      debugPrint('Error applyCouponToOrder: $e');
      return null;
    }
  }

  static Future<void> _incrementUsageCount(String discountId) async {
    try {
      await _client.rpc(
        'increment_discount_usage',
        params: {'p_discount_id': discountId},
      );
    } catch (e) {
      debugPrint('Error _incrementUsageCount: $e');
    }
  }

  /// Validate coupon before applying
  static Future<Map<String, dynamic>> validateCoupon({
    required String code,
    required double orderSubtotal,
    String? customerId,
  }) async {
    try {
      final discount = await getDiscountByCouponCode(code);
      if (discount == null) {
        return {'valid': false, 'error': 'ไม่พบรหัสคูปอง หรือคูปองหมดอายุ'};
      }

      if (!discount.isValid) {
        return {'valid': false, 'error': 'คูปองหมดอายุหรือถูกระงับการใช้งาน'};
      }

      if (discount.usageLimit != null &&
          discount.usedCount >= discount.usageLimit!) {
        return {'valid': false, 'error': 'คูปองถูกใช้ครบจำนวนแล้ว'};
      }

      if (discount.minAmount != null && orderSubtotal < discount.minAmount!) {
        return {
          'valid': false,
          'error':
              'ยอดสั่งซื้อขั้นต่ำต้องไม่น้อยกว่า ฿${discount.minAmount!.toStringAsFixed(2)}',
        };
      }

      return {'valid': true, 'discount': discount};
    } catch (e) {
      debugPrint('Error validateCoupon: $e');
      return {'valid': false, 'error': 'เกิดข้อผิดพลาดในการตรวจสอบคูปอง'};
    }
  }
}
