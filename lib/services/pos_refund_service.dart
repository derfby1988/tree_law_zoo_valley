import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/pos_refund_model.dart';

class PosRefundService {
  static final _client = Supabase.instance.client;

  /// สร้าง Void (ยกเลิกบิลทั้งหมด) — ผ่าน RPC (S-3) + idempotency key (S-4)
  static Future<PosRefund?> voidOrder({
    required String orderId,
    required double orderTotal,
    required String reason,
    required String userId,
    required String userName,
    String? approvedByUserId,
    String? approvedByName,
    String? idempotencyKey,
  }) async {
    // S-9: Validate non-negative
    if (orderTotal < 0) {
      debugPrint('❌ S-9: voidOrder orderTotal is negative');
      return null;
    }
    return _callRefundRpc(
      idempotencyKey: idempotencyKey,
      orderId: orderId,
      refundType: 'void',
      refundAmount: orderTotal,
      refundMethod: null,
      reason: reason,
      userId: userId,
      userName: userName,
      approvedByUserId: approvedByUserId,
      approvedByName: approvedByName,
    );
  }

  /// สร้าง Refund ทั้งบิล — ผ่าน RPC (S-3) + idempotency key (S-4)
  static Future<PosRefund?> refundFullOrder({
    required String orderId,
    required double orderTotal,
    required String refundMethod,
    required String reason,
    required String userId,
    required String userName,
    String? approvedByUserId,
    String? approvedByName,
    String? idempotencyKey,
  }) async {
    // S-9: Validate non-negative
    if (orderTotal < 0) {
      debugPrint('❌ S-9: refundFullOrder orderTotal is negative');
      return null;
    }
    return _callRefundRpc(
      idempotencyKey: idempotencyKey,
      orderId: orderId,
      refundType: 'full',
      refundAmount: orderTotal,
      refundMethod: refundMethod,
      reason: reason,
      userId: userId,
      userName: userName,
      approvedByUserId: approvedByUserId,
      approvedByName: approvedByName,
    );
  }

  /// สร้าง Refund บางรายการ — ผ่าน RPC (S-3) + idempotency key (S-4)
  static Future<PosRefund?> refundPartialOrder({
    required String orderId,
    required List<Map<String, dynamic>> refundLines,
    required String refundMethod,
    required String reason,
    required String userId,
    required String userName,
    String? approvedByUserId,
    String? approvedByName,
    String? idempotencyKey,
  }) async {
    try {
      // S-9: Validate non-negative
      for (final line in refundLines) {
        final qty = (line['quantity'] as int?) ?? 0;
        final amt = (line['refund_amount'] as double?) ?? 0;
        if (qty < 0 || amt < 0) {
          debugPrint('❌ S-9: refundPartialOrder negative qty or amount');
          return null;
        }
      }
      double totalRefundAmount = 0;
      for (final line in refundLines) {
        totalRefundAmount += (line['refund_amount'] as double);
      }

      final refundLinesPayload = refundLines
          .map(
            (line) => {
              'order_line_id': line['order_line_id'],
              'quantity': line['quantity'],
              'refund_amount': line['refund_amount'],
            },
          )
          .toList();

      return _callRefundRpc(
        idempotencyKey: idempotencyKey,
        orderId: orderId,
        refundType: 'partial',
        refundAmount: totalRefundAmount,
        refundMethod: refundMethod,
        reason: reason,
        userId: userId,
        userName: userName,
        approvedByUserId: approvedByUserId,
        approvedByName: approvedByName,
        refundLines: refundLinesPayload,
      );
    } catch (e) {
      debugPrint('Error refundPartialOrder: $e');
      return null;
    }
  }

  /// ดึงประวัติ refund ของ order
  static Future<List<PosRefund>> getRefundsByOrderId(String orderId) async {
    try {
      final result = await _client
          .from('pos_refunds')
          .select()
          .eq('order_id', orderId)
          .order('created_at', ascending: false);
      return (result as List).map((e) => PosRefund.fromMap(e)).toList();
    } catch (e) {
      debugPrint('Error getRefundsByOrderId: $e');
      return [];
    }
  }

  // =============================================
  // Private helpers
  // =============================================

  /// เรียก RPC refund_pos_order (S-3) — atomic + idempotency (S-4)
  /// RPC ครอบ: insert refund → อัปเดตบิล → status log → คืนสต็อก → reset โต๊ะ
  static Future<PosRefund?> _callRefundRpc({
    required String? idempotencyKey,
    required String orderId,
    required String refundType,
    required double refundAmount,
    String? refundMethod,
    required String reason,
    required String userId,
    required String userName,
    String? approvedByUserId,
    String? approvedByName,
    List<Map<String, dynamic>> refundLines = const [],
  }) async {
    try {
      final key =
          idempotencyKey ??
          'RFD-${DateTime.now().microsecondsSinceEpoch}-$userId';

      final response = await _client.rpc(
        'refund_pos_order',
        params: {
          'p_idempotency_key': key,
          'p_order_id': orderId,
          'p_refund_type': refundType,
          'p_refund_amount': refundAmount,
          'p_refund_method': refundMethod,
          'p_reason': reason,
          'p_user_id': userId,
          'p_user_name': userName,
          'p_approved_by_user_id': approvedByUserId,
          'p_approved_by_name': approvedByName,
          'p_refund_lines': refundLines,
        },
      );

      if (response == null) {
        debugPrint('❌ refund_pos_order RPC returned null');
        return null;
      }

      final result = Map<String, dynamic>.from(response as Map);
      final refundId = result['id']?.toString();

      // ดึงข้อมูล refund เต็มจาก DB เพื่อสร้าง PosRefund (RPC คืนแค่ summary)
      if (refundId != null && refundId.isNotEmpty) {
        final refundRow = await _client
            .from('pos_refunds')
            .select()
            .eq('id', refundId)
            .maybeSingle();
        if (refundRow != null) {
          return PosRefund.fromMap(Map<String, dynamic>.from(refundRow));
        }
      }

      debugPrint('✅ Refund via RPC: $refundType, amount: $refundAmount');
      return PosRefund.fromMap(result);
    } catch (e) {
      debugPrint('❌ Error refund_pos_order RPC: $e');
      return null;
    }
  }
}
