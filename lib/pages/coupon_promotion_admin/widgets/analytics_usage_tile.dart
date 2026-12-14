import 'package:flutter/material.dart';
import 'package:tree_law_zoo_valley/theme/app_design_system.dart';

class AnalyticsUsageTile extends StatelessWidget {
  const AnalyticsUsageTile({
    super.key,
    required this.usage,
    required this.onTap,
  });

  final Map<String, dynamic> usage;
  final VoidCallback onTap;

  String get _lastUsed {
    final lastUsed = usage['last_used']?.toString();
    if (lastUsed == null || lastUsed.isEmpty) return '-';
    try {
      final date = DateTime.parse(lastUsed);
      return '${date.day}/${date.month}/${date.year + 543}';
    } catch (_) {
      return lastUsed;
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = usage['type'] as String? ?? 'coupon';
    final isCoupon = type == 'coupon';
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

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: isCoupon
                      ? AppDesignSystem.primary.withValues(alpha: 0.8)
                      : Colors.orange.withValues(alpha: 0.8),
                  child: Icon(
                    isCoupon ? Icons.local_offer : Icons.campaign,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isCoupon
                                  ? AppDesignSystem.primary.withValues(
                                      alpha: 0.3,
                                    )
                                  : Colors.orange.withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: isCoupon
                                    ? AppDesignSystem.primary.withValues(
                                        alpha: 0.6,
                                      )
                                    : Colors.orange.withValues(alpha: 0.6),
                              ),
                            ),
                            child: Text(
                              isCoupon ? 'คูปอง' : 'โปรโมชั่น',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          Text(
                            'ใช้ $usageCount ครั้ง ($orderCount บิล)',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            'เฉลี่ย ฿${avgDiscount.toStringAsFixed(2)}/ครั้ง',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.7),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '-฿${totalDiscount.toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: Color(0xFFFF8A80),
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'ล่าสุด: $_lastUsed',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'ดูบิล',
                          style: TextStyle(
                            color: Colors.cyanAccent.withValues(alpha: 0.9),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          color: Colors.cyanAccent.withValues(alpha: 0.9),
                          size: 14,
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
