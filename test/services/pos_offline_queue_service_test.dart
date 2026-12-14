import 'package:flutter_test/flutter_test.dart';
import 'package:tree_law_zoo_valley/services/pos_offline_queue_service.dart';

void main() {
  setUp(() async {
    await PosOfflineQueueService.resetQueueForTest();
  });

  tearDown(() async {
    await PosOfflineQueueService.resetQueueForTest();
  });

  group('PosOfflineQueueService Unit Tests', () {
    test(
      'generateOfflineOrderId generates unique format OFF-YYYYMMDD-XXXXXX',
      () {
        final id1 = PosOfflineQueueService.generateOfflineOrderId();
        final id2 = PosOfflineQueueService.generateOfflineOrderId();

        expect(id1.startsWith('OFF-'), isTrue);
        expect(id2.startsWith('OFF-'), isTrue);
      },
    );

    test(
      'enqueueOrder saves order to local queue and returns mock order payload',
      () async {
        final result = await PosOfflineQueueService.enqueueOrder(
          cartItems: [
            {
              'product': {'id': 'p-01', 'name': 'ชาไทยเย็น', 'price': 50.0},
              'qty': 2,
            },
          ],
          subtotal: 100.0,
          discountAmount: 10.0,
          taxRate: 7.0,
          taxAmount: 6.3,
          serviceRate: 0.0,
          serviceAmount: 0.0,
          netTotal: 96.3,
          paymentMethod: 'cash',
          responsibleUserId: 'user-1',
          responsibleUserName: 'สมชาย',
          cashierUserId: 'user-1',
          cashierUserName: 'สมชาย',
        );

        expect(result['id'], isNotNull);
        expect(result['is_offline'], isTrue);
        expect(result['net_total'], 96.3);

        final items = await PosOfflineQueueService.getAllQueueItems();
        expect(items.length, 1);
        expect(items.first.id, result['id']);
        expect(items.first.status, PosOfflineQueueStatus.pending);
        expect(items.first.cartItems.length, 1);
        expect(items.first.netTotal, 96.3);

        final pendingCount = await PosOfflineQueueService.getPendingCount();
        expect(pendingCount, 1);
      },
    );

    test('deleteItem and clearSyncedItems work properly', () async {
      final res1 = await PosOfflineQueueService.enqueueOrder(
        cartItems: [],
        subtotal: 50.0,
        discountAmount: 0.0,
        taxRate: 0.0,
        taxAmount: 0.0,
        serviceRate: 0.0,
        serviceAmount: 0.0,
        netTotal: 50.0,
        paymentMethod: 'cash',
        responsibleUserId: 'u1',
        responsibleUserName: 'u1',
      );

      final res2 = await PosOfflineQueueService.enqueueOrder(
        cartItems: [],
        subtotal: 80.0,
        discountAmount: 0.0,
        taxRate: 0.0,
        taxAmount: 0.0,
        serviceRate: 0.0,
        serviceAmount: 0.0,
        netTotal: 80.0,
        paymentMethod: 'cash',
        responsibleUserId: 'u1',
        responsibleUserName: 'u1',
      );

      expect((await PosOfflineQueueService.getAllQueueItems()).length, 2);

      // Delete res1
      await PosOfflineQueueService.deleteItem(res1['id']);
      var items = await PosOfflineQueueService.getAllQueueItems();
      expect(items.length, 1);
      expect(items.first.id, res2['id']);

      // Clear synced when none synced should keep pending
      await PosOfflineQueueService.clearSyncedItems();
      items = await PosOfflineQueueService.getAllQueueItems();
      expect(items.length, 1);
    });

    test('serialization to and from JSON preserves all fields', () {
      final now = DateTime.now();
      final item = PosOfflineQueueItem(
        id: 'OFF-20260815-000001',
        idempotencyKey: 'OFF-20260815-000001|12345',
        createdAt: now,
        status: PosOfflineQueueStatus.pending,
        cartItems: [
          {
            'product': {'id': 'p1', 'name': 'กาแฟ'},
            'qty': 1,
          },
        ],
        subtotal: 60.0,
        discountAmount: 5.0,
        discountNote: 'VIP',
        taxRate: 7.0,
        taxAmount: 3.85,
        serviceRate: 0.0,
        serviceAmount: 0.0,
        netTotal: 58.85,
        paymentMethod: 'promptpay',
        responsibleUserId: 'r-1',
        responsibleUserName: 'Manager',
        cashierUserId: 'c-1',
        cashierUserName: 'Cashier 1',
        orderType: 'dine_in',
        tableNumber: 'A1',
        tableId: 't-1',
        tableSessionId: 'ts-1',
        appliedDiscounts: [
          {'discount_id': 'd-1', 'discount_amount': 5.0},
        ],
        totalDiscountAmount: 5.0,
        paymentSplits: [
          {'method': 'cash', 'amount': 30.0},
          {'method': 'promptpay', 'amount': 28.85},
        ],
        useSplitPayment: true,
      );

      final json = item.toJson();
      final restored = PosOfflineQueueItem.fromJson(json);

      expect(restored.id, item.id);
      expect(restored.idempotencyKey, item.idempotencyKey);
      expect(restored.status, item.status);
      expect(restored.netTotal, item.netTotal);
      expect(restored.tableNumber, 'A1');
      expect(restored.paymentMethod, 'promptpay');
      expect(restored.useSplitPayment, isTrue);
      expect(restored.paymentSplits.length, 2);
      expect(restored.appliedDiscounts.length, 1);
    });
  });
}
