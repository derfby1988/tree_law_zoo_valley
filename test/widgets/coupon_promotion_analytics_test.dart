import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tree_law_zoo_valley/pages/coupon_promotion_admin/coupon_promotion_admin_controller.dart';
import 'package:tree_law_zoo_valley/pages/coupon_promotion_admin/widgets/analytics_filter_panel.dart';
import 'package:tree_law_zoo_valley/pages/coupon_promotion_admin/widgets/analytics_summary_card.dart';
import 'package:tree_law_zoo_valley/pages/coupon_promotion_admin/widgets/analytics_tab_widget.dart';
import 'package:tree_law_zoo_valley/pages/coupon_promotion_admin/widgets/analytics_usage_tile.dart';

void main() {
  group('Coupon/Promotion Analytics - AnalyticsSummaryCard Tests', () {
    testWidgets('renders title, value, subtitle and badge properly', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AnalyticsSummaryCard(
              title: 'ยอดส่วนลดรวม',
              value: '฿1,250.00',
              icon: Icons.discount,
              subtitle: 'ส่วนลดที่ลูกค้าได้รับ',
              badge: 'Top',
            ),
          ),
        ),
      );

      expect(find.text('ยอดส่วนลดรวม'), findsOneWidget);
      expect(find.text('฿1,250.00'), findsOneWidget);
      expect(find.text('ส่วนลดที่ลูกค้าได้รับ'), findsOneWidget);
      expect(find.text('Top'), findsOneWidget);
    });
  });

  group('Coupon/Promotion Analytics - AnalyticsFilterPanel Tests', () {
    testWidgets('renders presets and triggers callback on chip select', (
      WidgetTester tester,
    ) async {
      String selectedPreset = 'all';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return AnalyticsFilterPanel(
                  startDate: null,
                  endDate: null,
                  datePreset: selectedPreset,
                  onPresetSelect: (val) {
                    setState(() {
                      selectedPreset = val;
                    });
                  },
                  onDateSelect: (_) {},
                  onSearch: () {},
                );
              },
            ),
          ),
        ),
      );

      expect(find.text('ทั้งหมด'), findsOneWidget);
      expect(find.text('วันนี้'), findsOneWidget);
      expect(find.text('7 วันล่าสุด'), findsOneWidget);
      expect(find.text('30 วันล่าสุด'), findsOneWidget);
      expect(find.text('เดือนนี้'), findsOneWidget);

      await tester.tap(find.text('7 วันล่าสุด'));
      await tester.pumpAndSettle();

      expect(selectedPreset, '7days');
    });
  });

  group('Coupon/Promotion Analytics - AnalyticsUsageTile Tests', () {
    testWidgets('displays coupon details, discount amounts and triggers tap', (
      WidgetTester tester,
    ) async {
      bool tapped = false;
      final usage = {
        'id': 'cp-001',
        'type': 'coupon',
        'name': 'ส่วนลดต้อนรับสมาชิกใหม่ 50 บาท',
        'usage_count': 12,
        'order_count': 10,
        'total_discount': 600.0,
        'avg_discount': 50.0,
        'last_used': '2026-08-15T12:00:00.000Z',
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnalyticsUsageTile(
              usage: usage,
              onTap: () {
                tapped = true;
              },
            ),
          ),
        ),
      );

      expect(find.text('ส่วนลดต้อนรับสมาชิกใหม่ 50 บาท'), findsOneWidget);
      expect(find.text('คูปอง'), findsOneWidget);
      expect(find.text('ใช้ 12 ครั้ง (10 บิล)'), findsOneWidget);
      expect(find.text('-฿600.00'), findsOneWidget);

      await tester.tap(find.byType(AnalyticsUsageTile));
      await tester.pumpAndSettle();

      expect(tapped, isTrue);
    });
  });

  group(
    'Coupon/Promotion Analytics - AnalyticsTabWidget Full Dashboard Tests',
    () {
      final mockSummary = {
        'total_usage': 45,
        'total_discount': 2250.0,
        'total_orders': 38,
        'total_sales_volume': 15800.0,
        'total_customers': 29,
        'avg_discount_per_order': 59.21,
        'coupon_usage': 30,
        'promotion_usage': 15,
        'coupon_discount': 1500.0,
        'promotion_discount': 750.0,
        'daily_trends': [
          {'date': '2026-08-14', 'count': 20, 'discount': 1000.0},
          {'date': '2026-08-15', 'count': 25, 'discount': 1250.0},
        ],
      };

      final mockUsageList = [
        {
          'id': 'cp-001',
          'type': 'coupon',
          'name': 'คูปองส่วนลด 100 บาท',
          'usage_count': 20,
          'order_count': 18,
          'total_discount': 2000.0,
          'avg_discount': 100.0,
          'last_used': '2026-08-15T10:00:00.000Z',
        },
        {
          'id': 'pm-001',
          'type': 'promotion',
          'name': 'โปรโมชั่นซื้อ 1 แถม 1 ชาเขียว',
          'usage_count': 15,
          'order_count': 12,
          'total_discount': 750.0,
          'avg_discount': 50.0,
          'last_used': '2026-08-15T11:30:00.000Z',
        },
      ];

      testWidgets(
        'renders all KPI cards, breakdown ratios, daily trends and usage table',
        (WidgetTester tester) async {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: AnalyticsTabWidget(
                  summary: mockSummary,
                  usageData: mockUsageList,
                  isLoading: false,
                  startDate: null,
                  endDate: null,
                  onSelectDate: (_) {},
                  onApplyFilter: () {},
                  onUsageTap: (_) {},
                ),
              ),
            ),
          );

          // KPI Metrics Cards
          expect(find.text('ยอดส่วนลดรวม'), findsOneWidget);
          expect(find.text('฿2250.00'), findsOneWidget);
          expect(find.text('ยอดขายบิลส่วนลด'), findsOneWidget);
          expect(find.text('฿15800.00'), findsOneWidget);
          expect(find.text('45 ครั้ง'), findsOneWidget);
          expect(find.text('38 บิล'), findsOneWidget);
          expect(find.text('29 คน'), findsOneWidget);
          expect(find.text('฿59.21'), findsOneWidget);

          // Breakdown & Trends
          expect(
            find.text('สัดส่วนการใช้งาน (คูปอง vs โปรโมชั่น)'),
            findsOneWidget,
          );
          expect(
            find.text('แนวโน้มการใช้งานรายวัน (Daily Trend)'),
            findsOneWidget,
          );

          // Top performers
          expect(
            find.text('คูปอง / โปรโมชั่นยอดนิยมอันดับต้น (Top Performers)'),
            findsOneWidget,
          );

          // Usage list section
          expect(find.text('รายการคูปองและโปรโมชั่นทั้งหมด'), findsOneWidget);
          expect(find.text('2 รายการ'), findsOneWidget);
          expect(
            find.text('คูปองส่วนลด 100 บาท'),
            findsNWidgets(2),
          ); // in Top Performers and list
        },
      );

      testWidgets('renders empty state correctly when usage data is empty', (
        WidgetTester tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AnalyticsTabWidget(
                summary: null,
                usageData: const [],
                isLoading: false,
                startDate: null,
                endDate: null,
                onSelectDate: (_) {},
                onApplyFilter: () {},
                onUsageTap: (_) {},
              ),
            ),
          ),
        );

        expect(
          find.text('ไม่พบข้อมูลการใช้งานคูปอง/โปรโมชั่น'),
          findsOneWidget,
        );
        expect(
          find.text('ลองปรับเปลี่ยนช่วงเวลาหรือประเภทตัวกรองด้านบน'),
          findsOneWidget,
        );
      });
    },
  );

  group('Coupon/Promotion Analytics - Controller State & Filters', () {
    test('filters usage data by type and search query correctly', () {
      final ctrl = CouponPromotionAdminController();
      ctrl.usageData = [
        {'id': '1', 'type': 'coupon', 'name': 'VIP Coupon 20%'},
        {'id': '2', 'type': 'coupon', 'name': 'Welcome 50 THB'},
        {'id': '3', 'type': 'promotion', 'name': 'Buy 1 Get 1 Coffee'},
      ];

      expect(ctrl.filteredUsageData.length, 3);

      ctrl.setAnalyticsTypeFilter('coupon');
      expect(ctrl.filteredUsageData.length, 2);

      ctrl.setAnalyticsSearchQuery('VIP');
      expect(ctrl.filteredUsageData.length, 1);
      expect(ctrl.filteredUsageData.first['name'], 'VIP Coupon 20%');

      ctrl.setAnalyticsSearchQuery('');
      ctrl.setAnalyticsTypeFilter('promotion');
      expect(ctrl.filteredUsageData.length, 1);
      expect(ctrl.filteredUsageData.first['name'], 'Buy 1 Get 1 Coffee');
    });

    test('date presets set appropriate date ranges', () {
      final ctrl = CouponPromotionAdminController();

      ctrl.setAnalyticsDatePreset('all');
      expect(ctrl.analyticsStartDate, isNull);
      expect(ctrl.analyticsEndDate, isNull);
      expect(ctrl.analyticsDatePreset, 'all');

      ctrl.setAnalyticsDatePreset('today');
      expect(ctrl.analyticsStartDate, isNotNull);
      expect(ctrl.analyticsEndDate, isNotNull);
      expect(ctrl.analyticsDatePreset, 'today');
    });
  });
}
