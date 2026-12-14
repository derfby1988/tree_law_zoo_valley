import 'package:flutter/material.dart';
import 'package:tree_law_zoo_valley/theme/app_design_system.dart';

typedef DateSelectCallback = void Function(bool isStartDate);

class AnalyticsFilterPanel extends StatelessWidget {
  const AnalyticsFilterPanel({
    super.key,
    required this.startDate,
    required this.endDate,
    required this.onDateSelect,
    required this.onSearch,
    this.datePreset = 'all',
    this.onPresetSelect,
    this.typeFilter = 'all',
    this.onTypeFilterChanged,
    this.searchQuery = '',
    this.onSearchQueryChanged,
  });

  final DateTime? startDate;
  final DateTime? endDate;
  final DateSelectCallback onDateSelect;
  final VoidCallback onSearch;
  final String datePreset;
  final ValueChanged<String>? onPresetSelect;
  final String typeFilter;
  final ValueChanged<String>? onTypeFilterChanged;
  final String searchQuery;
  final ValueChanged<String>? onSearchQueryChanged;

  String _formatLabel(DateTime? date, String fallback) {
    if (date == null) return fallback;
    return '${date.day}/${date.month}/${date.year + 543}';
  }

  Widget _buildPresetChip(String label, String value) {
    final isSelected = datePreset == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8, bottom: 8),
      child: ChoiceChip(
        label: Text(
          label,
          style: TextStyle(
            color: isSelected
                ? Colors.white
                : Colors.white.withValues(alpha: 0.8),
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            fontSize: 12,
          ),
        ),
        selected: isSelected,
        selectedColor: AppDesignSystem.primary,
        backgroundColor: Colors.white.withValues(alpha: 0.1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: isSelected
                ? Colors.white.withValues(alpha: 0.5)
                : Colors.white.withValues(alpha: 0.15),
          ),
        ),
        onSelected: (_) => onPresetSelect?.call(value),
      ),
    );
  }

  Widget _buildDateField(String label, DateTime? date, bool isStart) {
    return Expanded(
      child: GestureDetector(
        onTap: () => onDateSelect(isStart),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today,
                color: Colors.white.withValues(alpha: 0.7),
                size: 16,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                        fontSize: 10,
                      ),
                    ),
                    Text(
                      _formatLabel(date, '-'),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.95),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                  const Icon(Icons.tune, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'ตัวกรองและช่วงเวลาวิเคราะห์',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.95),
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.refresh, color: Colors.white70),
                tooltip: 'รีเฟรชข้อมูล',
                onPressed: onSearch,
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Quick presets chips
          Wrap(
            children: [
              _buildPresetChip('ทั้งหมด', 'all'),
              _buildPresetChip('วันนี้', 'today'),
              _buildPresetChip('7 วันล่าสุด', '7days'),
              _buildPresetChip('30 วันล่าสุด', '30days'),
              _buildPresetChip('เดือนนี้', 'this_month'),
            ],
          ),
          const SizedBox(height: 8),
          // Date Pickers and Actions
          Row(
            children: [
              _buildDateField('วันที่เริ่มต้น', startDate, true),
              const SizedBox(width: 8),
              _buildDateField('วันที่สิ้นสุด', endDate, false),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: onSearch,
                icon: const Icon(Icons.search, size: 16),
                label: const Text('กรอง'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppDesignSystem.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Search and Type selector
          Row(
            children: [
              // Type filter
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: typeFilter,
                    dropdownColor: AppDesignSystem.secondary,
                    icon: const Icon(
                      Icons.arrow_drop_down,
                      color: Colors.white70,
                    ),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    items: const [
                      DropdownMenuItem(
                        value: 'all',
                        child: Text('ประเภท: ทั้งหมด'),
                      ),
                      DropdownMenuItem(
                        value: 'coupon',
                        child: Text('ประเภท: คูปอง'),
                      ),
                      DropdownMenuItem(
                        value: 'promotion',
                        child: Text('ประเภท: โปรโมชั่น'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        onTypeFilterChanged?.call(val);
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Search field
              Expanded(
                child: TextField(
                  controller: TextEditingController(text: searchQuery)
                    ..selection = TextSelection.fromPosition(
                      TextPosition(offset: searchQuery.length),
                    ),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'ค้นหาชื่อคูปอง/โปรโมชั่น...',
                    hintStyle: TextStyle(
                      color: Colors.white.withValues(alpha: 0.5),
                      fontSize: 13,
                    ),
                    prefixIcon: const Icon(
                      Icons.search,
                      color: Colors.white70,
                      size: 18,
                    ),
                    suffixIcon: searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(
                              Icons.clear,
                              color: Colors.white70,
                              size: 16,
                            ),
                            onPressed: () => onSearchQueryChanged?.call(''),
                          )
                        : null,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.08),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                        color: Colors.white,
                        width: 1.5,
                      ),
                    ),
                  ),
                  onChanged: (val) => onSearchQueryChanged?.call(val),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
