import 'package:flutter/material.dart';

import 'package:tree_law_zoo_valley/theme/app_design_system.dart';
import 'package:tree_law_zoo_valley/models/pos_discount_model.dart';
import 'package:tree_law_zoo_valley/models/pos_promotion_model.dart';
import 'package:tree_law_zoo_valley/services/permission_service.dart';
import 'package:tree_law_zoo_valley/pages/promotion_form_page.dart';
import 'package:tree_law_zoo_valley/pages/promotion_product_picker_page.dart';
import 'package:tree_law_zoo_valley/pages/promotion_governance_page.dart';
import 'package:tree_law_zoo_valley/pages/coupon_promotion_admin/coupon_promotion_admin_controller.dart';
import 'package:tree_law_zoo_valley/pages/coupon_promotion_admin/dialogs/coupon_form_dialog.dart';
import 'package:tree_law_zoo_valley/pages/coupon_promotion_admin/dialogs/promotion_form_dialog.dart';

mixin CouponPromotionAdminDialogs {
  CouponPromotionAdminController get controller;

  // =============================================
  // Coupon Dialogs
  // =============================================

  void showAddCouponDialog(BuildContext context) {
    showCouponDialog(context, title: 'เพิ่มคูปองใหม่');
  }

  void showEditCouponDialog(BuildContext context, PosDiscount coupon) {
    showCouponDialog(context, title: 'แก้ไขคูปอง', existing: coupon);
  }

  void showCouponDialog(
    BuildContext context, {
    required String title,
    PosDiscount? existing,
    bool defaultDailyMode = false,
  }) {
    showDialog(
      context: context,
      builder: (_) => CouponFormDialog(
        title: title,
        existing: existing,
        categories: controller.categories,
        products: controller.allProducts,
        defaultDailyMode: defaultDailyMode,
        onSubmit: (result) async {
          bool success;
          if (existing == null) {
            success = await controller.addCoupon(
              name: result.name,
              description: result.description,
              discountType: result.discountType,
              scope: result.scope,
              value: result.value,
              maxDiscount: result.maxDiscount,
              minAmount: result.minAmount,
              stackable: result.stackable,
              isActive: result.isActive,
              applicableCategoryIds: result.applicableCategoryIds,
              applicableProductIds: result.applicableProductIds,
              couponCode: result.couponCode,
              usageLimit: result.usageLimit,
              usageLimitPerCustomer: result.usageLimitPerCustomer,
              usageLimitPerDay: result.usageLimitPerDay,
              lifecycleStatus: result.lifecycleStatus,
              applicableChannels: result.applicableChannels,
              requireInStock: result.requireInStock,
              requireSufficientIngredients: result.requireSufficientIngredients,
              includePendingProcurement: result.includePendingProcurement,
              showInCouponTab: result.showInCouponTab,
              showInPosDiscountDialog: result.showInPosDiscountDialog,
              startAt: result.startAt,
              endAt: result.endAt,
              targetingRule: result.targetingRule,
            );
          } else {
            success = await controller.updateCoupon(
              id: existing.id,
              name: result.name,
              description: result.description,
              discountType: result.discountType,
              scope: result.scope,
              value: result.value,
              maxDiscount: result.maxDiscount,
              minAmount: result.minAmount,
              stackable: result.stackable,
              isActive: result.isActive,
              applicableCategoryIds: result.applicableCategoryIds,
              applicableProductIds: result.applicableProductIds,
              couponCode: result.couponCode,
              usageLimit: result.usageLimit,
              usageLimitPerCustomer: result.usageLimitPerCustomer,
              usageLimitPerDay: result.usageLimitPerDay,
              lifecycleStatus: result.lifecycleStatus,
              applicableChannels: result.applicableChannels,
              requireInStock: result.requireInStock,
              requireSufficientIngredients: result.requireSufficientIngredients,
              includePendingProcurement: result.includePendingProcurement,
              showInCouponTab: result.showInCouponTab,
              showInPosDiscountDialog: result.showInPosDiscountDialog,
              startAt: result.startAt,
              endAt: result.endAt,
              targetingRule: result.targetingRule,
            );
          }
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  success
                      ? (existing == null
                            ? 'เพิ่มคูปองสำเร็จ'
                            : 'แก้ไขคูปองสำเร็จ')
                      : (existing == null
                            ? 'เพิ่มคูปองไม่สำเร็จ'
                            : 'แก้ไขคูปองไม่สำเร็จ'),
                ),
                backgroundColor: success
                    ? AppDesignSystem.primary
                    : AppDesignSystem.danger,
              ),
            );
          }
        },
      ),
    );
  }

  // =============================================
  // Promotion Dialogs
  // =============================================

  void showAddPromotionDialog(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const PromotionFormPage()),
    ).then((result) {
      if (result == true) {
        controller.loadData();
      }
    });
  }

  void showEditPromotionDialog(BuildContext context, PosPromotion promotion) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PromotionFormPage(promotionId: promotion.id),
      ),
    ).then((result) {
      if (result == true) {
        controller.loadData();
      }
    });
  }

  void showPromotionDialog(
    BuildContext context, {
    required String title,
    PosPromotion? existing,
  }) {
    showDialog(
      context: context,
      builder: (_) => PromotionFormDialog(
        title: title,
        existing: existing,
        coupons: controller.coupons,
        userGroups: controller.userGroups,
        products: controller.allProducts,
        onSubmit: (result) async {
          bool success;
          if (existing == null) {
            success = await controller.addPromotion(
              name: result.name,
              description: result.description,
              promotionType: result.promotionType,
              discountId: result.discountId,
              applicableUserGroupIds: result.applicableUserGroupIds,
              isActive: result.isActive,
              startAt: result.startAt,
              endAt: result.endAt,
              items: result.items,
            );
          } else {
            success = await controller.updatePromotion(
              id: existing.id,
              name: result.name,
              description: result.description,
              promotionType: result.promotionType,
              discountId: result.discountId,
              applicableUserGroupIds: result.applicableUserGroupIds,
              isActive: result.isActive,
              startAt: result.startAt,
              endAt: result.endAt,
              items: result.items,
            );
          }
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  success
                      ? (existing == null
                            ? 'เพิ่มโปรโมชั่นสำเร็จ'
                            : 'แก้ไขโปรโมชั่นสำเร็จ')
                      : (existing == null
                            ? 'เพิ่มโปรโมชั่นไม่สำเร็จ'
                            : 'แก้ไขโปรโมชั่นไม่สำเร็จ'),
                ),
                backgroundColor: success
                    ? AppDesignSystem.primary
                    : AppDesignSystem.danger,
              ),
            );
          }
        },
      ),
    );
  }

  // =============================================
  // Delete Confirmation
  // =============================================

  void showDeleteConfirmDialog(
    BuildContext context, {
    required String title,
    required String message,
    required VoidCallback onConfirm,
  }) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('ยกเลิก'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              onConfirm();
            },
            child: const Text('ลบ', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  // =============================================
  // Analytics Dialogs
  // =============================================

  Future<void> selectDate(BuildContext context, bool isStartDate) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: isStartDate
          ? controller.analyticsStartDate ?? DateTime.now()
          : controller.analyticsEndDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );

    if (picked != null) {
      if (isStartDate) {
        controller.setAnalyticsStartDate(picked);
      } else {
        controller.setAnalyticsEndDate(picked);
      }
    }
  }

  void showUsageDetails(BuildContext context, Map<String, dynamic> usage) {
    final isCoupon = usage['type'] == 'coupon';
    final name = usage['name']?.toString() ?? 'ไม่ระบุชื่อ';
    final usageCount = usage['usage_count'] ?? 0;
    final totalDiscount = ((usage['total_discount'] ?? 0) as num).toDouble();
    final orderCount = usage['order_count'] ?? usageCount;
    final avgDiscount =
        ((usage['avg_discount'] ??
                    (usageCount > 0
                        ? totalDiscount / (usageCount as int)
                        : 0.0))
                as num)
            .toDouble();
    final lastUsed =
        usage['last_used']?.toString() ?? usage['last_used_at']?.toString();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: isCoupon
                  ? AppDesignSystem.primary
                  : Colors.orange,
              child: Icon(
                isCoupon ? Icons.local_offer : Icons.campaign,
                color: Colors.white,
                size: 16,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                name,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: (isCoupon ? AppDesignSystem.primary : Colors.orange)
                    .withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: (isCoupon ? AppDesignSystem.primary : Colors.orange)
                      .withValues(alpha: 0.3),
                ),
              ),
              child: Text(
                'ประเภท: ${isCoupon ? 'คูปองส่วนลด' : 'โปรโมชั่น'}',
                style: TextStyle(
                  color: isCoupon
                      ? AppDesignSystem.primary
                      : Colors.orange[800],
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'จำนวนครั้งที่ใช้:',
                  style: TextStyle(color: Colors.black54),
                ),
                Text(
                  '$usageCount ครั้ง',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'จำนวนบิลที่เกี่ยวข้อง:',
                  style: TextStyle(color: Colors.black54),
                ),
                Text(
                  '$orderCount บิล',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'ยอดส่วนลดรวม:',
                  style: TextStyle(color: Colors.black54),
                ),
                Text(
                  '-฿${totalDiscount.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'ส่วนลดเฉลี่ยต่อครั้ง:',
                  style: TextStyle(color: Colors.black54),
                ),
                Text(
                  '฿${avgDiscount.toStringAsFixed(2)}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            if (lastUsed != null && lastUsed.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'ใช้ล่าสุดเมื่อ:',
                    style: TextStyle(color: Colors.black54),
                  ),
                  Text(
                    (() {
                      try {
                        final dt = DateTime.parse(lastUsed);
                        return '${dt.day}/${dt.month}/${dt.year + 543}';
                      } catch (_) {
                        return lastUsed;
                      }
                    })(),
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('ปิด'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              showOrderDetails(context, usage);
            },
            icon: const Icon(Icons.receipt_long, size: 16),
            label: const Text('ดูรายละเอียดออเดอร์'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppDesignSystem.primary,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  void showOrderDetails(
    BuildContext context,
    Map<String, dynamic> usage,
  ) async {
    controller.isLoadingAnalytics = true;
    controller.notify();

    try {
      final orderDetails = await controller.getOrderDetailsForDiscount(usage);

      controller.isLoadingAnalytics = false;
      controller.notify();

      if (context.mounted) {
        showDialog(
          context: context,
          builder: (context) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Container(
              width: MediaQuery.of(context).size.width * 0.85,
              height: MediaQuery.of(context).size.height * 0.75,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.receipt_long,
                            color: AppDesignSystem.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'รายละเอียดออเดอร์: ${usage['name'] ?? ''}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'พบทั้งหมด ${orderDetails.length} รายการออเดอร์ที่ใช้สิทธิ์',
                    style: TextStyle(color: Colors.grey[600], fontSize: 13),
                  ),
                  const Divider(height: 24),
                  Expanded(
                    child: orderDetails.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.receipt_outlined,
                                  size: 48,
                                  color: Colors.grey[400],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'ไม่มีข้อมูลออเดอร์ในช่วงเวลาที่เลือก',
                                  style: TextStyle(color: Colors.grey[600]),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            itemCount: orderDetails.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final order = orderDetails[index];
                              final orderDate = order['order_date']?.toString();
                              String dateDisplay = '-';
                              if (orderDate != null) {
                                try {
                                  final dt = DateTime.parse(orderDate);
                                  dateDisplay =
                                      '${dt.day}/${dt.month}/${dt.year + 543} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
                                } catch (_) {
                                  dateDisplay = orderDate;
                                }
                              }

                              final discountAmt =
                                  ((order['discount_amount'] ?? 0) as num)
                                      .toDouble();
                              final orderTotal =
                                  ((order['order_total'] ?? 0) as num)
                                      .toDouble();

                              return Card(
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  side: BorderSide(color: Colors.grey[300]!),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 3,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: AppDesignSystem.primary
                                                      .withValues(alpha: 0.1),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  '#${order['order_number'] ?? 'N/A'}',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    color:
                                                        AppDesignSystem.primary,
                                                    fontSize: 13,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                dateDisplay,
                                                style: TextStyle(
                                                  color: Colors.grey[600],
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ),
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: [
                                              Text(
                                                '-฿${discountAmt.toStringAsFixed(2)}',
                                                style: const TextStyle(
                                                  color: Colors.red,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                ),
                                              ),
                                              if (orderTotal > 0)
                                                Text(
                                                  'ยอดบิล: ฿${orderTotal.toStringAsFixed(2)}',
                                                  style: TextStyle(
                                                    color: Colors.grey[600],
                                                    fontSize: 11,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.person_outline,
                                            size: 14,
                                            color: Colors.grey[600],
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            'ลูกค้า: ${order['customer_name'] ?? 'ลูกค้าทั่วไป (Walk-in)'}',
                                            style: TextStyle(
                                              color: Colors.grey[700],
                                              fontSize: 12,
                                            ),
                                          ),
                                          if (order['customer_phone'] != null &&
                                              order['customer_phone'] !=
                                                  '-') ...[
                                            const SizedBox(width: 8),
                                            Text(
                                              '(${order['customer_phone']})',
                                              style: TextStyle(
                                                color: Colors.grey[500],
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
    } catch (e) {
      controller.isLoadingAnalytics = false;
      controller.notify();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('เกิดข้อผิดพลาด: $e')));
      }
    }
  }

  // =============================================
  // Expiry Promotion Creation
  // =============================================

  Future<void> createPromotionFromExpiringProduct(
    BuildContext context,
    Map<String, dynamic> product,
  ) async {
    final promotionMetadata =
        product['promotion_metadata'] as Map<String, dynamic>? ?? {};
    final suggestedDiscount =
        promotionMetadata['suggested_discount_percent'] as int? ?? 20;

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PromotionFormPage(
          initialName: 'โปรโมชั่นระบาย ${product['product_name']}',
          initialDescription:
              product['promotion_reason'] as String? ?? 'สินค้าใกล้หมดอายุ',
          initialDiscountPercent: suggestedDiscount.toDouble(),
          initialSelectedProducts: [product['product_id'] as String],
        ),
      ),
    );

    if (result == true) {
      controller.loadData();
      controller.loadExpiringData();
    }
  }

  Future<void> createPromotionFromExpiringIngredient(
    BuildContext context,
    Map<String, dynamic> ingredient,
  ) async {
    final promotionMetadata =
        ingredient['promotion_metadata'] as Map<String, dynamic>? ?? {};
    final suggestedDiscount =
        promotionMetadata['suggested_discount_percent'] as int? ?? 20;
    final affectedRecipes =
        promotionMetadata['affected_recipes'] as List<dynamic>? ?? [];

    final productIds = affectedRecipes
        .map((r) => r['output_product_id'] as String?)
        .where((id) => id != null)
        .cast<String>()
        .toList();

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PromotionFormPage(
          initialName:
              'โปรโมชั่นระบายวัตถุดิบ ${ingredient['ingredient_name']}',
          initialDescription:
              ingredient['promotion_reason'] as String? ??
              'วัตถุดิบใกล้หมดอายุ',
          initialDiscountPercent: suggestedDiscount.toDouble(),
          initialSelectedProducts: productIds,
        ),
      ),
    );

    if (result == true) {
      controller.loadData();
      controller.loadExpiringData();
    }
  }

  // =============================================
  // Product Picker
  // =============================================

  Future<void> openProductPicker(BuildContext context) async {
    final result = await Navigator.push<List<Map<String, dynamic>>>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            const PromotionProductPickerPage(initiallySelectedProducts: []),
      ),
    );

    if (result != null && result.isNotEmpty) {
      debugPrint('Selected ${result.length} products for promotion');
    }
  }

  // =============================================
  // Governance Navigation
  // =============================================

  void navigateToGovernancePage(BuildContext context) async {
    try {
      final hasPermission = PermissionService.hasPermission('governance_view');

      if (!hasPermission) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('คุณไม่มีสิทธิเข้าถึงการควบคุมและตรวจสอบ'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      if (context.mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const PromotionGovernancePage(),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('เกิดข้อผิดพลาด: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // =============================================
  // Delete Actions (with snackbar feedback)
  // =============================================

  Future<void> deleteCoupon(BuildContext context, String couponId) async {
    final success = await controller.deleteCoupon(couponId);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(success ? 'ลบคูปองสำเร็จ' : 'ลบคูปองไม่สำเร็จ'),
          backgroundColor: success
              ? AppDesignSystem.primary
              : AppDesignSystem.danger,
        ),
      );
    }
  }

  Future<void> deletePromotion(BuildContext context, String promotionId) async {
    final success = await controller.deletePromotion(promotionId);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(success ? 'ลบโปรโมชั่นสำเร็จ' : 'ลบโปรโมชั่นไม่สำเร็จ'),
          backgroundColor: success
              ? AppDesignSystem.primary
              : AppDesignSystem.danger,
        ),
      );
    }
  }

  // =============================================
  // Analytics with error handling
  // =============================================

  Future<void> loadAnalyticsDataWithFeedback(BuildContext context) async {
    try {
      await controller.loadAnalyticsData();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('เกิดข้อผิดพลาด: $e')));
      }
    }
  }
}
