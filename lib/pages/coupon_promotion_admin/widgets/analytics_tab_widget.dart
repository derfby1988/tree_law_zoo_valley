import 'package:flutter/material.dart';
import 'package:tree_law_zoo_valley/theme/app_design_system.dart';

import 'analytics_filter_panel.dart';
import 'analytics_summary_card.dart';
import 'analytics_usage_tile.dart';

typedef AnalyticsUsageTap = void Function(Map<String, dynamic> usage);

class AnalyticsTabWidget extends StatelessWidget {
  const AnalyticsTabWidget({
    super.key,
    required this.summary,
    required this.usageData,
    required this.isLoading,
    required this.startDate,
    required this.endDate,
    required this.onSelectDate,
    required this.onApplyFilter,
    required this.onUsageTap,
    this.datePreset = 'all',
    this.onPresetSelect,
    this.typeFilter = 'all',
    this.onTypeFilterChanged,
    this.searchQuery = '',
    this.onSearchQueryChanged,
  });

  final Map<String, dynamic>? summary;
  final List<Map<String, dynamic>> usageData;
  final bool isLoading;
  final DateTime? startDate;
  final DateTime? endDate;
  final ValueChanged<bool> onSelectDate;
  final VoidCallback onApplyFilter;
  final AnalyticsUsageTap onUsageTap;
  final String datePreset;
  final ValueChanged<String>? onPresetSelect;
  final String typeFilter;
  final ValueChanged<String>? onTypeFilterChanged;
  final String searchQuery;
  final ValueChanged<String>? onSearchQueryChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Filter Panel
          AnalyticsFilterPanel(
            startDate: startDate,
            endDate: endDate,
            onDateSelect: onSelectDate,
            onSearch: onApplyFilter,
            datePreset: datePreset,
            onPresetSelect: onPresetSelect,
            typeFilter: typeFilter,
            onTypeFilterChanged: onTypeFilterChanged,
            searchQuery: searchQuery,
            onSearchQueryChanged: onSearchQueryChanged,
          ),

          // 2. Metrics & KPI Summary Section
          if (summary != null) ...[
            _buildKpiMetricsGrid(context, summary!),
            const SizedBox(height: 12),
            _buildTypeBreakdownAndTrend(context, summary!),
            const SizedBox(height: 12),
            _buildTopPerformersSection(context, usageData),
          ],

          // 3. Detailed Usage List Section
          const SizedBox(height: 12),
          _buildUsageListSection(context),
        ],
      ),
    );
  }

  Widget _buildKpiMetricsGrid(BuildContext context, Map<String, dynamic> sum) {
    final totalUsage = sum['total_usage'] ?? 0;
    final totalDiscount = ((sum['total_discount'] ?? 0) as num).toDouble();
    final totalOrders = sum['total_orders'] ?? 0;
    final totalSalesVolume = ((sum['total_sales_volume'] ?? 0) as num)
        .toDouble();
    final totalCustomers = sum['total_customers'] ?? 0;
    final avgDiscount = ((sum['avg_discount_per_order'] ?? 0) as num)
        .toDouble();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final crossAxisCount = width < 600 ? 2 : (width < 1000 ? 3 : 6);

          final cards = [
            AnalyticsSummaryCard(
              title: 'ยอดส่วนลดรวม',
              value: '฿${totalDiscount.toStringAsFixed(2)}',
              icon: Icons.discount,
              accentColor: const Color(0xFFFF5252),
              subtitle: 'ส่วนลดที่ลูกค้าได้รับ',
            ),
            AnalyticsSummaryCard(
              title: 'ยอดขายบิลส่วนลด',
              value: '฿${totalSalesVolume.toStringAsFixed(2)}',
              icon: Icons.payments,
              accentColor: const Color(0xFF69F0AE),
              subtitle: 'มูลค่ายอดขายที่ใช้โปร/คูปอง',
            ),
            AnalyticsSummaryCard(
              title: 'จำนวนครั้งที่ใช้',
              value: '$totalUsage ครั้ง',
              icon: Icons.confirmation_number,
              accentColor: const Color(0xFFFFD740),
              subtitle: 'ยอดการแลกสิทธิ์ทั้งหมด',
            ),
            AnalyticsSummaryCard(
              title: 'ออเดอร์ที่ใช้ส่วนลด',
              value: '$totalOrders บิล',
              icon: Icons.receipt_long,
              accentColor: const Color(0xFF40C4FF),
              subtitle: 'บิลที่ได้รับส่วนลด',
            ),
            AnalyticsSummaryCard(
              title: 'ลูกค้าที่ได้รับสิทธิ์',
              value: '$totalCustomers คน',
              icon: Icons.people_alt,
              accentColor: const Color(0xFFE040FB),
              subtitle: 'สมาชิก/ลูกค้าที่ใช้สิทธิ์',
            ),
            AnalyticsSummaryCard(
              title: 'ส่วนลดเฉลี่ย/บิล',
              value: '฿${avgDiscount.toStringAsFixed(2)}',
              icon: Icons.calculate,
              accentColor: const Color(0xFF64FFDA),
              subtitle: 'เฉลี่ยต่อออเดอร์',
            ),
          ];

          return GridView.count(
            crossAxisCount: crossAxisCount,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: width < 600 ? 1.45 : (width < 1000 ? 1.4 : 1.35),
            children: cards,
          );
        },
      ),
    );
  }

  Widget _buildTypeBreakdownAndTrend(
    BuildContext context,
    Map<String, dynamic> sum,
  ) {
    final couponUsage = (sum['coupon_usage'] ?? 0) as int;
    final promoUsage = (sum['promotion_usage'] ?? 0) as int;
    final couponDiscount = ((sum['coupon_discount'] ?? 0) as num).toDouble();
    final promoDiscount = ((sum['promotion_discount'] ?? 0) as num).toDouble();
    final totalUsage = couponUsage + promoUsage;

    final couponRatio = totalUsage > 0 ? (couponUsage / totalUsage) : 0.5;
    final promoRatio = totalUsage > 0 ? (promoUsage / totalUsage) : 0.5;

    final dailyTrends =
        (sum['daily_trends'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ??
        [];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isStacked = constraints.maxWidth < 850;

          final breakdownCard = Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.pie_chart, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'สัดส่วนการใช้งาน (คูปอง vs โปรโมชั่น)',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Visual Ratio Bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    height: 16,
                    child: Row(
                      children: [
                        Expanded(
                          flex: (couponRatio * 100).toInt().clamp(1, 99),
                          child: Container(color: AppDesignSystem.primary),
                        ),
                        Expanded(
                          flex: (promoRatio * 100).toInt().clamp(1, 99),
                          child: Container(color: Colors.orange),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    // Coupon Stat
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: AppDesignSystem.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'คูปอง (${(couponRatio * 100).toStringAsFixed(0)}%)',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '$couponUsage ครั้ง (฿${couponDiscount.toStringAsFixed(2)})',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    // Promotion Stat
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                            color: Colors.orange,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'โปรโมชั่น (${(promoRatio * 100).toStringAsFixed(0)}%)',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '$promoUsage ครั้ง (฿${promoDiscount.toStringAsFixed(2)})',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          );

          final trendCard = Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.show_chart,
                          color: Colors.white,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'แนวโน้มการใช้งานรายวัน (Daily Trend)',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.95),
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '${dailyTrends.length} วัน',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (dailyTrends.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'ไม่มีข้อมูลแนวโน้มในช่วงเวลานี้',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.6),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  )
                else
                  SizedBox(
                    height: 80,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: dailyTrends.length,
                      itemBuilder: (context, index) {
                        final item = dailyTrends[index];
                        final dateStr = (item['date'] ?? '').toString();
                        final parts = dateStr.split('-');
                        final dayMonth = parts.length >= 3
                            ? '${parts[2]}/${parts[1]}'
                            : dateStr;
                        final count = (item['count'] ?? 0) as int;
                        final discount = ((item['discount'] ?? 0) as num)
                            .toDouble();

                        return Container(
                          margin: const EdgeInsets.only(right: 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.1),
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                dayMonth,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$count ครั้ง',
                                style: const TextStyle(
                                  color: Colors.cyanAccent,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '฿${discount.toStringAsFixed(0)}',
                                style: const TextStyle(
                                  color: Color(0xFFFF8A80),
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );

          if (isStacked) {
            return Column(
              children: [breakdownCard, const SizedBox(height: 12), trendCard],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 4, child: breakdownCard),
              const SizedBox(width: 12),
              Expanded(flex: 6, child: trendCard),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTopPerformersSection(
    BuildContext context,
    List<Map<String, dynamic>> items,
  ) {
    if (items.isEmpty) return const SizedBox.shrink();

    // Top 3 by usage
    final topItems = items.take(3).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.emoji_events, color: Colors.amber, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'คูปอง / โปรโมชั่นยอดนิยมอันดับต้น (Top Performers)',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...topItems.asMap().entries.map((entry) {
              final rank = entry.key + 1;
              final item = entry.value;
              final name = item['name'] ?? 'ไม่ระบุชื่อ';
              final count = item['usage_count'] ?? 0;
              final total = ((item['total_discount'] ?? 0) as num).toDouble();
              final isCoupon = item['type'] == 'coupon';

              final rankColors = [
                Colors.amber,
                const Color(0xFFCFD8DC),
                const Color(0xFFCD7F32),
              ];
              final rankColor = rank <= 3
                  ? rankColors[rank - 1]
                  : Colors.white70;

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: rankColor.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: rankColor.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                        border: Border.all(color: rankColor),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '#$rank',
                        style: TextStyle(
                          color: rankColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 10,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      isCoupon ? Icons.local_offer : Icons.campaign,
                      color: isCoupon ? AppDesignSystem.primary : Colors.orange,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$count ครั้ง',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '-฿${total.toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: Color(0xFFFF8A80),
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildUsageListSection(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.list_alt, color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'รายการคูปองและโปรโมชั่นทั้งหมด',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.95),
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${usageData.length} รายการ',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (isLoading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            )
          else if (usageData.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.analytics_outlined,
                      size: 56,
                      color: Colors.white.withValues(alpha: 0.4),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'ไม่พบข้อมูลการใช้งานคูปอง/โปรโมชั่น',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'ลองปรับเปลี่ยนช่วงเวลาหรือประเภทตัวกรองด้านบน',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: usageData.length,
              itemBuilder: (context, index) {
                final usage = usageData[index];
                return AnalyticsUsageTile(
                  usage: usage,
                  onTap: () => onUsageTap(usage),
                );
              },
            ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
