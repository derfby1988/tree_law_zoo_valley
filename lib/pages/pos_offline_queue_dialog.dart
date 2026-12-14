import 'package:flutter/material.dart';
import 'package:tree_law_zoo_valley/services/pos_offline_queue_service.dart';
import 'package:tree_law_zoo_valley/theme/app_design_system.dart';

class PosOfflineQueueDialog extends StatefulWidget {
  const PosOfflineQueueDialog({super.key, this.onQueueUpdated});

  final VoidCallback? onQueueUpdated;

  static Future<void> show(
    BuildContext context, {
    VoidCallback? onQueueUpdated,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) =>
          PosOfflineQueueDialog(onQueueUpdated: onQueueUpdated),
    );
  }

  @override
  State<PosOfflineQueueDialog> createState() => _PosOfflineQueueDialogState();
}

class _PosOfflineQueueDialogState extends State<PosOfflineQueueDialog> {
  List<PosOfflineQueueItem> _items = [];
  bool _isLoading = true;
  bool _isSyncing = false;
  String? _syncStatusMessage;

  @override
  void initState() {
    super.initState();
    _loadQueue();
  }

  Future<void> _loadQueue() async {
    final items = await PosOfflineQueueService.getAllQueueItems();
    if (mounted) {
      setState(() {
        _items = items;
        _isLoading = false;
      });
      widget.onQueueUpdated?.call();
    }
  }

  Future<void> _syncAll() async {
    setState(() {
      _isSyncing = true;
      _syncStatusMessage = 'กำลังซิงก์ข้อมูลออฟไลน์ขึ้นเซิร์ฟเวอร์...';
    });

    final result = await PosOfflineQueueService.syncAllPending();

    if (!mounted) return;
    setState(() {
      _isSyncing = false;
      _syncStatusMessage = result.isAllSuccess
          ? 'ซิงก์สำเร็จ ${result.successCount}/${result.total} บิล'
          : 'ซิงก์สำเร็จ ${result.successCount} บิล, ล้มเหลว ${result.failedCount} บิล';
    });

    await _loadQueue();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_syncStatusMessage!),
        backgroundColor: result.isAllSuccess ? Colors.green : Colors.orange,
      ),
    );
  }

  Future<void> _syncSingle(PosOfflineQueueItem item) async {
    setState(() => _isSyncing = true);
    final ok = await PosOfflineQueueService.syncItem(item.id);
    if (!mounted) return;
    setState(() => _isSyncing = false);
    await _loadQueue();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'ซิงก์บิล #${item.id} สำเร็จแล้ว'
              : 'ซิงก์บิล #${item.id} ไม่สำเร็จ',
        ),
        backgroundColor: ok ? Colors.green : Colors.red,
      ),
    );
  }

  Future<void> _deleteItem(PosOfflineQueueItem item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันการลบบิลออฟไลน์'),
        content: Text(
          'คุณต้องการลบบิล #${item.id} ออกจากคิวหรือไม่? ข้อมูลนี้จะไม่ถูกส่งขึ้นเซิร์ฟเวอร์',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text(
              'ลบรายการ',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await PosOfflineQueueService.deleteItem(item.id);
      await _loadQueue();
    }
  }

  Future<void> _clearSynced() async {
    await PosOfflineQueueService.clearSyncedItems();
    await _loadQueue();
  }

  void _viewOrderDetails(PosOfflineQueueItem item) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.receipt, color: AppDesignSystem.primary),
            const SizedBox(width: 8),
            Text('รายการสินค้าบิล #${item.id}'),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'เวลาที่บันทึก: ${item.createdAt.toString().split('.')[0]}',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 8),
              Text(
                'วิธีชำระ: ${item.paymentMethod} | แคชเชียร์: ${item.cashierUserName ?? item.responsibleUserName}',
                style: const TextStyle(fontSize: 12),
              ),
              const Divider(height: 16),
              ...item.cartItems.map((c) {
                final product = c['product'] as Map<String, dynamic>?;
                final name = product?['name'] ?? 'สินค้า';
                final qty = c['qty'] ?? 1;
                final price = ((product?['price'] ?? 0) as num).toDouble();
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '$name x $qty',
                        style: const TextStyle(fontSize: 13),
                      ),
                      Text(
                        '฿${(price * qty).toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'ยอดสุทธิ:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '฿${item.netTotal.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Colors.green,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ปิด'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = _items
        .where(
          (e) =>
              e.status == PosOfflineQueueStatus.pending ||
              e.status == PosOfflineQueueStatus.failed,
        )
        .length;
    final syncedCount = _items
        .where((e) => e.status == PosOfflineQueueStatus.synced)
        .length;
    final failedCount = _items
        .where((e) => e.status == PosOfflineQueueStatus.failed)
        .length;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: MediaQuery.of(context).size.width > 700
            ? 650
            : MediaQuery.of(context).size.width * 0.95,
        height: MediaQuery.of(context).size.height * 0.8,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.cloud_sync,
                          color: Colors.amber,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'คิวบิลออฟไลน์ (POS Offline Queue)',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              'บันทึกบิลระหว่างเน็ตหลุด พร้อมระบบส่งขึ้นคลาวด์',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey[600],
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Metric summary cards
            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    title: 'รอซิงก์',
                    count: pendingCount,
                    color: Colors.amber,
                    icon: Icons.hourglass_top,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMetricCard(
                    title: 'ซิงก์สำเร็จ',
                    count: syncedCount,
                    color: Colors.green,
                    icon: Icons.check_circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMetricCard(
                    title: 'ข้อผิดพลาด',
                    count: failedCount,
                    color: Colors.red,
                    icon: Icons.error_outline,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Action toolbar
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: _isSyncing || pendingCount == 0 ? null : _syncAll,
                  icon: _isSyncing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.sync, size: 18),
                  label: Text(
                    _isSyncing
                        ? 'กำลังซิงก์...'
                        : 'ซิงก์ข้อมูลทั้งหมด ($pendingCount)',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppDesignSystem.primary,
                    foregroundColor: Colors.white,
                  ),
                ),
                if (syncedCount > 0)
                  OutlinedButton.icon(
                    onPressed: _clearSynced,
                    icon: const Icon(Icons.delete_sweep, size: 18),
                    label: const Text('ล้างบิลที่ซิงก์แล้ว'),
                  ),
                IconButton(
                  onPressed: _loadQueue,
                  icon: const Icon(Icons.refresh),
                  tooltip: 'รีเฟรชคิว',
                ),
              ],
            ),
            const Divider(height: 24),

            // List of items
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _items.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.cloud_done,
                            size: 56,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'ไม่มีบิลที่ค้างอยู่ในคิวออฟไลน์',
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.grey[600],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'ทุกออเดอร์ได้รับการบันทึกขึ้นเซิร์ฟเวอร์เรียบร้อยแล้ว',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[500],
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      itemCount: _items.length,
                      separatorBuilder: (_, index) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final item = _items[index];
                        return _buildQueueItemCard(item);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required int count,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 11, color: Colors.grey[700]),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '$count บิล',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQueueItemCard(PosOfflineQueueItem item) {
    Color statusColor;
    String statusText;
    IconData statusIcon;

    switch (item.status) {
      case PosOfflineQueueStatus.pending:
        statusColor = Colors.amber;
        statusText = 'รอซิงก์';
        statusIcon = Icons.hourglass_top;
        break;
      case PosOfflineQueueStatus.syncing:
        statusColor = Colors.blue;
        statusText = 'กำลังซิงก์';
        statusIcon = Icons.sync;
        break;
      case PosOfflineQueueStatus.synced:
        statusColor = Colors.green;
        statusText = 'ซิงก์แล้ว';
        statusIcon = Icons.check_circle;
        break;
      case PosOfflineQueueStatus.failed:
        statusColor = Colors.red;
        statusText = 'ล้มเหลว';
        statusIcon = Icons.error;
        break;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[300]!),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.grey[300]!),
                    ),
                    child: Text(
                      '#${item.id}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(statusIcon, color: statusColor, size: 12),
                        const SizedBox(width: 4),
                        Text(
                          statusText,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Text(
                '฿${item.netTotal.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: Colors.green,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${item.cartItems.length} รายการสินค้า | วิธีชำระ: ${item.paymentMethod}',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
              Text(
                '${item.createdAt.day}/${item.createdAt.month} ${item.createdAt.hour.toString().padLeft(2, '0')}:${item.createdAt.minute.toString().padLeft(2, '0')}',
                style: TextStyle(fontSize: 11, color: Colors.grey[500]),
              ),
            ],
          ),
          if (item.errorMessage != null && item.errorMessage!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'ข้อผิดพลาด: ${item.errorMessage}',
              style: const TextStyle(fontSize: 11, color: Colors.red),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: () => _viewOrderDetails(item),
                icon: const Icon(Icons.info_outline, size: 14),
                label: const Text('ดูบิล', style: TextStyle(fontSize: 12)),
              ),
              if (item.status != PosOfflineQueueStatus.synced) ...[
                const SizedBox(width: 4),
                TextButton.icon(
                  onPressed: _isSyncing ? null : () => _syncSingle(item),
                  icon: const Icon(Icons.sync, size: 14),
                  label: const Text(
                    'ซิงก์บิลนี้',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
              const SizedBox(width: 4),
              IconButton(
                onPressed: () => _deleteItem(item),
                icon: const Icon(
                  Icons.delete_outline,
                  size: 16,
                  color: Colors.grey,
                ),
                tooltip: 'ลบออกจากคิว',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
