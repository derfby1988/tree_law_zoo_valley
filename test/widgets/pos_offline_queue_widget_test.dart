import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tree_law_zoo_valley/pages/pos_offline_queue_dialog.dart';
import 'package:tree_law_zoo_valley/services/pos_offline_queue_service.dart';
import 'package:tree_law_zoo_valley/widgets/pos/pos_header_widget.dart';

void main() {
  setUp(() async {
    await PosOfflineQueueService.resetQueueForTest();
  });

  tearDown(() async {
    await PosOfflineQueueService.resetQueueForTest();
  });

  group('PosOfflineQueue Widget Tests', () {
    testWidgets(
      'PosHeaderWidget renders offline queue indicator chip when pending > 0',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        bool tapped = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PosHeaderWidget(
                brandName: 'Tree Law Zoo Valley',
                userName: 'Admin',
                dateStr: '15 ส.ค. 69',
                timeStr: '12:00 น.',
                salesStaffUsers: const [],
                onBack: () {},
                onTableTap: () {},
                onStaffSelected: (_) {},
                onOpenShift: () {},
                onCloseShift: () {},
                accentGreen: Colors.green,
                textPrimary: Colors.black,
                textSecondary: Colors.grey,
                bgColor: Colors.grey[100]!,
                cardColor: Colors.white,
                borderColor: Colors.grey[300]!,
                iconGradient: const LinearGradient(
                  colors: [Colors.green, Colors.teal],
                ),
                offlinePendingCount: 3,
                onOfflineQueueTap: () => tapped = true,
              ),
            ),
          ),
        );

        expect(find.text('คิวออฟไลน์ (3)'), findsOneWidget);

        await tester.tap(find.text('คิวออฟไลน์ (3)'));
        await tester.pumpAndSettle();

        expect(tapped, isTrue);
      },
    );

    testWidgets('PosOfflineQueueDialog renders empty state properly', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.runAsync(() async {
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: PosOfflineQueueDialog())),
        );
        await Future.delayed(const Duration(milliseconds: 100));
      });

      await tester.pump();

      expect(find.text('คิวบิลออฟไลน์ (POS Offline Queue)'), findsOneWidget);
      expect(find.text('ไม่มีบิลที่ค้างอยู่ในคิวออฟไลน์'), findsOneWidget);
      expect(find.text('0 บิล'), findsNWidgets(3)); // Pending, Synced, Failed
    });

    testWidgets('PosOfflineQueueDialog renders queued items and item details', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.runAsync(() async {
        await PosOfflineQueueService.enqueueOrder(
          cartItems: [
            {
              'product': {'id': 'p1', 'name': 'ชาเขียวนมเย็น', 'price': 65.0},
              'qty': 2,
            },
          ],
          subtotal: 130.0,
          discountAmount: 0.0,
          taxRate: 0.0,
          taxAmount: 0.0,
          serviceRate: 0.0,
          serviceAmount: 0.0,
          netTotal: 130.0,
          paymentMethod: 'cash',
          responsibleUserId: 'u1',
          responsibleUserName: 'พนักงานขาย 1',
          cashierUserId: 'u1',
          cashierUserName: 'พนักงานขาย 1',
        );

        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: PosOfflineQueueDialog())),
        );
        await Future.delayed(const Duration(milliseconds: 100));
      });

      await tester.pump();

      expect(find.text('1 บิล'), findsOneWidget); // 1 pending
      expect(find.text('฿130.00'), findsOneWidget);
      expect(
        find.text('รอซิงก์'),
        findsNWidgets(2),
      ); // summary card + item card
      expect(find.text('ดูบิล'), findsOneWidget);
      expect(find.text('ซิงก์บิลนี้'), findsOneWidget);
    });
  });
}
