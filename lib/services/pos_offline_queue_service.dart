import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:tree_law_zoo_valley/services/inventory_service.dart';
import 'package:tree_law_zoo_valley/services/pos_discount_service.dart';
import 'package:tree_law_zoo_valley/services/pos_payment_split_service.dart';

enum PosOfflineQueueStatus { pending, syncing, synced, failed }

class PosOfflineQueueItem {
  final String id; // e.g. OFF-20260815-12345678
  final String idempotencyKey;
  final DateTime createdAt;
  final PosOfflineQueueStatus status;
  final String? errorMessage;
  final String? syncedOrderId;
  final DateTime? syncedAt;

  // Order payload fields
  final List<Map<String, dynamic>> cartItems;
  final double subtotal;
  final double discountAmount;
  final String? discountNote;
  final double taxRate;
  final double taxAmount;
  final double serviceRate;
  final double serviceAmount;
  final double netTotal;
  final String paymentMethod;
  final String responsibleUserId;
  final String responsibleUserName;
  final String? cashierUserId;
  final String? cashierUserName;
  final String orderType;
  final String? tableNumber;
  final String? tableId;
  final String? tableSessionId;
  final String? customerUserId;
  final String? customerName;
  final String? userName;
  final List<Map<String, dynamic>> appliedDiscounts;
  final double totalDiscountAmount;
  final String? customerId;
  final double loyaltyPointsRedeemed;
  final double loyaltyDiscountAmount;
  final String? shiftId;
  final List<Map<String, dynamic>> paymentSplits;
  final bool useSplitPayment;

  const PosOfflineQueueItem({
    required this.id,
    required this.idempotencyKey,
    required this.createdAt,
    this.status = PosOfflineQueueStatus.pending,
    this.errorMessage,
    this.syncedOrderId,
    this.syncedAt,
    required this.cartItems,
    required this.subtotal,
    required this.discountAmount,
    this.discountNote,
    required this.taxRate,
    required this.taxAmount,
    required this.serviceRate,
    required this.serviceAmount,
    required this.netTotal,
    required this.paymentMethod,
    required this.responsibleUserId,
    required this.responsibleUserName,
    this.cashierUserId,
    this.cashierUserName,
    this.orderType = 'walk_in',
    this.tableNumber,
    this.tableId,
    this.tableSessionId,
    this.customerUserId,
    this.customerName,
    this.userName,
    this.appliedDiscounts = const [],
    this.totalDiscountAmount = 0,
    this.customerId,
    this.loyaltyPointsRedeemed = 0,
    this.loyaltyDiscountAmount = 0,
    this.shiftId,
    this.paymentSplits = const [],
    this.useSplitPayment = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'idempotency_key': idempotencyKey,
    'created_at': createdAt.toIso8601String(),
    'status': status.name,
    'error_message': errorMessage,
    'synced_order_id': syncedOrderId,
    'synced_at': syncedAt?.toIso8601String(),
    'cart_items': cartItems,
    'subtotal': subtotal,
    'discount_amount': discountAmount,
    'discount_note': discountNote,
    'tax_rate': taxRate,
    'tax_amount': taxAmount,
    'service_rate': serviceRate,
    'service_amount': serviceAmount,
    'net_total': netTotal,
    'payment_method': paymentMethod,
    'responsible_user_id': responsibleUserId,
    'responsible_user_name': responsibleUserName,
    'cashier_user_id': cashierUserId,
    'cashier_user_name': cashierUserName,
    'order_type': orderType,
    'table_number': tableNumber,
    'table_id': tableId,
    'table_session_id': tableSessionId,
    'customer_user_id': customerUserId,
    'customer_name': customerName,
    'user_name': userName,
    'applied_discounts': appliedDiscounts,
    'total_discount_amount': totalDiscountAmount,
    'customer_id': customerId,
    'loyalty_points_redeemed': loyaltyPointsRedeemed,
    'loyalty_discount_amount': loyaltyDiscountAmount,
    'shift_id': shiftId,
    'payment_splits': paymentSplits,
    'use_split_payment': useSplitPayment,
  };

  factory PosOfflineQueueItem.fromJson(Map<String, dynamic> json) {
    return PosOfflineQueueItem(
      id: json['id']?.toString() ?? '',
      idempotencyKey:
          json['idempotency_key']?.toString() ?? json['id']?.toString() ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      status: PosOfflineQueueStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => PosOfflineQueueStatus.pending,
      ),
      errorMessage: json['error_message']?.toString(),
      syncedOrderId: json['synced_order_id']?.toString(),
      syncedAt: json['synced_at'] != null
          ? DateTime.tryParse(json['synced_at'].toString())
          : null,
      cartItems:
          (json['cart_items'] as List<dynamic>?)
              ?.cast<Map<String, dynamic>>() ??
          [],
      subtotal: ((json['subtotal'] ?? 0) as num).toDouble(),
      discountAmount: ((json['discount_amount'] ?? 0) as num).toDouble(),
      discountNote: json['discount_note']?.toString(),
      taxRate: ((json['tax_rate'] ?? 0) as num).toDouble(),
      taxAmount: ((json['tax_amount'] ?? 0) as num).toDouble(),
      serviceRate: ((json['service_rate'] ?? 0) as num).toDouble(),
      serviceAmount: ((json['service_amount'] ?? 0) as num).toDouble(),
      netTotal: ((json['net_total'] ?? 0) as num).toDouble(),
      paymentMethod: json['payment_method']?.toString() ?? 'cash',
      responsibleUserId: json['responsible_user_id']?.toString() ?? '',
      responsibleUserName: json['responsible_user_name']?.toString() ?? '',
      cashierUserId: json['cashier_user_id']?.toString(),
      cashierUserName: json['cashier_user_name']?.toString(),
      orderType: json['order_type']?.toString() ?? 'walk_in',
      tableNumber: json['table_number']?.toString(),
      tableId: json['table_id']?.toString(),
      tableSessionId: json['table_session_id']?.toString(),
      customerUserId: json['customer_user_id']?.toString(),
      customerName: json['customer_name']?.toString(),
      userName: json['user_name']?.toString(),
      appliedDiscounts:
          (json['applied_discounts'] as List<dynamic>?)
              ?.cast<Map<String, dynamic>>() ??
          [],
      totalDiscountAmount: ((json['total_discount_amount'] ?? 0) as num)
          .toDouble(),
      customerId: json['customer_id']?.toString(),
      loyaltyPointsRedeemed: ((json['loyalty_points_redeemed'] ?? 0) as num)
          .toDouble(),
      loyaltyDiscountAmount: ((json['loyalty_discount_amount'] ?? 0) as num)
          .toDouble(),
      shiftId: json['shift_id']?.toString(),
      paymentSplits:
          (json['payment_splits'] as List<dynamic>?)
              ?.cast<Map<String, dynamic>>() ??
          [],
      useSplitPayment: json['use_split_payment'] == true,
    );
  }

  PosOfflineQueueItem copyWith({
    PosOfflineQueueStatus? status,
    String? errorMessage,
    String? syncedOrderId,
    DateTime? syncedAt,
  }) {
    return PosOfflineQueueItem(
      id: id,
      idempotencyKey: idempotencyKey,
      createdAt: createdAt,
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
      syncedOrderId: syncedOrderId ?? this.syncedOrderId,
      syncedAt: syncedAt ?? this.syncedAt,
      cartItems: cartItems,
      subtotal: subtotal,
      discountAmount: discountAmount,
      discountNote: discountNote,
      taxRate: taxRate,
      taxAmount: taxAmount,
      serviceRate: serviceRate,
      serviceAmount: serviceAmount,
      netTotal: netTotal,
      paymentMethod: paymentMethod,
      responsibleUserId: responsibleUserId,
      responsibleUserName: responsibleUserName,
      cashierUserId: cashierUserId,
      cashierUserName: cashierUserName,
      orderType: orderType,
      tableNumber: tableNumber,
      tableId: tableId,
      tableSessionId: tableSessionId,
      customerUserId: customerUserId,
      customerName: customerName,
      userName: userName,
      appliedDiscounts: appliedDiscounts,
      totalDiscountAmount: totalDiscountAmount,
      customerId: customerId,
      loyaltyPointsRedeemed: loyaltyPointsRedeemed,
      loyaltyDiscountAmount: loyaltyDiscountAmount,
      shiftId: shiftId,
      paymentSplits: paymentSplits,
      useSplitPayment: useSplitPayment,
    );
  }
}

class PosOfflineBatchSyncResult {
  final int total;
  final int successCount;
  final int failedCount;
  final List<String> errors;

  const PosOfflineBatchSyncResult({
    required this.total,
    required this.successCount,
    required this.failedCount,
    required this.errors,
  });

  bool get isAllSuccess => failedCount == 0;
}

class PosOfflineQueueService {
  static const String _queueFileName = 'tlz_pos_offline_order_queue.json';
  static List<PosOfflineQueueItem>? _inMemoryCache;

  static Future<File> _getQueueFile() async {
    final dir = Directory.systemTemp;
    return File('${dir.path}/$_queueFileName');
  }

  /// อ่านคิวทั้งหมดจากไฟล์
  static Future<List<PosOfflineQueueItem>> getAllQueueItems() async {
    if (_inMemoryCache != null) {
      return List.unmodifiable(_inMemoryCache!);
    }

    try {
      final file = await _getQueueFile();
      if (!await file.exists()) {
        _inMemoryCache = [];
        return [];
      }

      final raw = await file.readAsString();
      if (raw.trim().isEmpty) {
        _inMemoryCache = [];
        return [];
      }

      final decoded = jsonDecode(raw);
      if (decoded is List) {
        _inMemoryCache = decoded
            .whereType<Map>()
            .map(
              (e) => PosOfflineQueueItem.fromJson(Map<String, dynamic>.from(e)),
            )
            .toList();
        return List.unmodifiable(_inMemoryCache!);
      }
      _inMemoryCache = [];
      return [];
    } catch (e) {
      debugPrint('Error PosOfflineQueueService.getAllQueueItems: $e');
      _inMemoryCache = [];
      return [];
    }
  }

  /// บันทึกคิวลงไฟล์
  static Future<void> _persistQueue(List<PosOfflineQueueItem> items) async {
    _inMemoryCache = List.from(items);
    try {
      final file = await _getQueueFile();
      final jsonList = items.map((e) => e.toJson()).toList();
      await file.writeAsString(jsonEncode(jsonList));
    } catch (e) {
      debugPrint('Error PosOfflineQueueService._persistQueue: $e');
    }
  }

  static int _offlineSequenceCounter = 0;

  /// สร้าง Offline Order ID
  static String generateOfflineOrderId() {
    final now = DateTime.now();
    final dateStr =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    _offlineSequenceCounter = (_offlineSequenceCounter + 1) % 10000;
    final seq = _offlineSequenceCounter.toString().padLeft(4, '0');
    final micros = (now.microsecondsSinceEpoch % 10000).toString().padLeft(
      4,
      '0',
    );
    return 'OFF-$dateStr-$micros-$seq';
  }

  /// บันทึกออเดอร์ลง Offline Queue และคืนค่า Mock Result เพื่อให้หน้า POS ทำงานต่อได้
  static Future<Map<String, dynamic>> enqueueOrder({
    required List<Map<String, dynamic>> cartItems,
    required double subtotal,
    required double discountAmount,
    String? discountNote,
    required double taxRate,
    required double taxAmount,
    required double serviceRate,
    required double serviceAmount,
    required double netTotal,
    required String paymentMethod,
    required String responsibleUserId,
    required String responsibleUserName,
    String? cashierUserId,
    String? cashierUserName,
    String orderType = 'walk_in',
    String? tableNumber,
    String? tableId,
    String? tableSessionId,
    String? customerUserId,
    String? customerName,
    String? userName,
    List<Map<String, dynamic>> appliedDiscounts = const [],
    double totalDiscountAmount = 0,
    String? customerId,
    double loyaltyPointsRedeemed = 0,
    double loyaltyDiscountAmount = 0,
    String? shiftId,
    List<Map<String, dynamic>> paymentSplits = const [],
    bool useSplitPayment = false,
    String? idempotencyKey,
  }) async {
    final offlineId = generateOfflineOrderId();
    final finalIdempotencyKey =
        idempotencyKey ?? '$offlineId|${DateTime.now().millisecondsSinceEpoch}';

    final newItem = PosOfflineQueueItem(
      id: offlineId,
      idempotencyKey: finalIdempotencyKey,
      createdAt: DateTime.now(),
      status: PosOfflineQueueStatus.pending,
      cartItems: cartItems,
      subtotal: subtotal,
      discountAmount: discountAmount,
      discountNote: discountNote,
      taxRate: taxRate,
      taxAmount: taxAmount,
      serviceRate: serviceRate,
      serviceAmount: serviceAmount,
      netTotal: netTotal,
      paymentMethod: paymentMethod,
      responsibleUserId: responsibleUserId,
      responsibleUserName: responsibleUserName,
      cashierUserId: cashierUserId,
      cashierUserName: cashierUserName,
      orderType: orderType,
      tableNumber: tableNumber,
      tableId: tableId,
      tableSessionId: tableSessionId,
      customerUserId: customerUserId,
      customerName: customerName,
      userName: userName,
      appliedDiscounts: appliedDiscounts,
      totalDiscountAmount: totalDiscountAmount,
      customerId: customerId,
      loyaltyPointsRedeemed: loyaltyPointsRedeemed,
      loyaltyDiscountAmount: loyaltyDiscountAmount,
      shiftId: shiftId,
      paymentSplits: paymentSplits,
      useSplitPayment: useSplitPayment,
    );

    final currentQueue = (await getAllQueueItems()).toList();
    currentQueue.insert(0, newItem);
    await _persistQueue(currentQueue);

    return {
      'id': offlineId,
      'order_number': offlineId,
      'net_total': netTotal,
      'payment_method': paymentMethod,
      'is_offline': true,
      'created_at': newItem.createdAt.toIso8601String(),
    };
  }

  /// ดึงจำนวนบิลที่รอการซิงก์
  static Future<int> getPendingCount() async {
    final items = await getAllQueueItems();
    return items
        .where(
          (e) =>
              e.status == PosOfflineQueueStatus.pending ||
              e.status == PosOfflineQueueStatus.failed,
        )
        .length;
  }

  /// ซิงก์เฉพาะรายการที่เลือกขึ้นเซิร์ฟเวอร์
  static Future<bool> syncItem(String offlineOrderId) async {
    final items = (await getAllQueueItems()).toList();
    final index = items.indexWhere((e) => e.id == offlineOrderId);
    if (index == -1) return false;

    final item = items[index];
    if (item.status == PosOfflineQueueStatus.synced) return true;

    // Update to syncing
    items[index] = item.copyWith(status: PosOfflineQueueStatus.syncing);
    await _persistQueue(items);

    try {
      // 1. Replay Create POS Order
      final result = await InventoryService.createPosOrder(
        cartItems: item.cartItems,
        subtotal: item.subtotal,
        discountAmount: item.discountAmount,
        discountNote: item.discountNote != null
            ? '${item.discountNote} (ซิงก์จากบิลออฟไลน์ #${item.id})'
            : 'ซิงก์จากบิลออฟไลน์ #${item.id}',
        taxRate: item.taxRate,
        taxAmount: item.taxAmount,
        serviceRate: item.serviceRate,
        serviceAmount: item.serviceAmount,
        netTotal: item.netTotal,
        paymentMethod: item.paymentMethod,
        responsibleUserId: item.responsibleUserId,
        responsibleUserName: item.responsibleUserName,
        cashierUserId: item.cashierUserId,
        cashierUserName: item.cashierUserName,
        orderType: item.orderType,
        tableNumber: item.tableNumber,
        tableId: item.tableId,
        tableSessionId: item.tableSessionId,
        customerUserId: item.customerUserId,
        customerName: item.customerName,
        userName: item.userName,
        appliedDiscounts: item.appliedDiscounts,
        totalDiscountAmount: item.totalDiscountAmount,
        customerId: item.customerId,
        loyaltyPointsRedeemed: item.loyaltyPointsRedeemed,
        loyaltyDiscountAmount: item.loyaltyDiscountAmount,
        shiftId: item.shiftId,
        idempotencyKey: item.idempotencyKey,
      );

      if (result == null || result['id'] == null) {
        throw Exception('เซิร์ฟเวอร์ไม่สามารถสร้างออเดอร์ได้');
      }

      final serverOrderId = result['id'].toString();

      // 2. Replay Split Payments (ใช้ key เดียวกัน กัน replay ซ้ำ)
      if (item.useSplitPayment && item.paymentSplits.isNotEmpty) {
        try {
          await PosPaymentSplitService.savePaymentSplits(
            orderId: serverOrderId,
            splits: item.paymentSplits,
            idempotencyKey: '${item.idempotencyKey}|split',
          );
        } catch (e) {
          debugPrint('Sync split payment warning: $e');
        }
      }

      // 3. Replay Discount Usage Records
      for (final discountData in item.appliedDiscounts) {
        final discountId = discountData['discount_id']?.toString();
        final discountAmount = ((discountData['discount_amount'] ?? 0) as num)
            .toDouble();
        final couponCode = discountData['coupon_code']?.toString();

        if (discountId != null && discountId.isNotEmpty) {
          try {
            await PosDiscountService.recordDiscountUsage(
              orderId: serverOrderId,
              discountId: discountId,
              discountAmount: discountAmount,
              couponCode: couponCode,
              customerId: item.customerId,
              appliedBy: item.cashierUserId ?? item.responsibleUserId,
            );
          } catch (e) {
            debugPrint('Sync discount record warning: $e');
          }
        }
      }

      // Mark as synced
      items[index] = item.copyWith(
        status: PosOfflineQueueStatus.synced,
        syncedOrderId: serverOrderId,
        syncedAt: DateTime.now(),
        errorMessage: null,
      );
      await _persistQueue(items);
      return true;
    } catch (e) {
      debugPrint('Sync failed for offline order ${item.id}: $e');
      items[index] = item.copyWith(
        status: PosOfflineQueueStatus.failed,
        errorMessage: e.toString(),
      );
      await _persistQueue(items);
      return false;
    }
  }

  /// ซิงก์บิลออฟไลน์ที่ค้างอยู่ทั้งหมด
  static Future<PosOfflineBatchSyncResult> syncAllPending() async {
    final items = await getAllQueueItems();
    final pendingItems = items
        .where(
          (e) =>
              e.status == PosOfflineQueueStatus.pending ||
              e.status == PosOfflineQueueStatus.failed,
        )
        .toList();

    int success = 0;
    int failed = 0;
    final errors = <String>[];

    for (final item in pendingItems) {
      final ok = await syncItem(item.id);
      if (ok) {
        success++;
      } else {
        failed++;
        errors.add('บิล #${item.id}: ซิงก์ไม่สำเร็จ');
      }
    }

    return PosOfflineBatchSyncResult(
      total: pendingItems.length,
      successCount: success,
      failedCount: failed,
      errors: errors,
    );
  }

  /// ลบรายการออกจากคิว
  static Future<void> deleteItem(String offlineOrderId) async {
    final items = (await getAllQueueItems()).toList();
    items.removeWhere((e) => e.id == offlineOrderId);
    await _persistQueue(items);
  }

  /// ล้างรายการที่ซิงก์สำเร็จแล้ว
  static Future<void> clearSyncedItems() async {
    final items = (await getAllQueueItems()).toList();
    items.removeWhere((e) => e.status == PosOfflineQueueStatus.synced);
    await _persistQueue(items);
  }

  /// ล้างคิวทั้งหมด (สำหรับ test หรือ reset)
  static Future<void> resetQueueForTest() async {
    _inMemoryCache = [];
    try {
      final file = await _getQueueFile();
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}
