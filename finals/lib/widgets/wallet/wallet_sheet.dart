import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../constants/colors.dart';
import '../../store/wallet_store.dart';
import '../../constants/app_colors.dart';

// ─────────────────────────────────────────────────────────────
// DeductFrom — where the money for an expense comes from
// ─────────────────────────────────────────────────────────────
enum DeductFrom {
  perDiem,
  academics,
  discretionary,
  savings,
  doNotDeduct;

  String get label {
    switch (this) {
      case DeductFrom.perDiem:
        return 'Per Diem';
      case DeductFrom.academics:
        return 'Academics';
      case DeductFrom.discretionary:
        return 'Discretionary';
      case DeductFrom.savings:
        return 'Savings';
      case DeductFrom.doNotDeduct:
        return 'Others';
    }
  }

  IconData get icon {
    switch (this) {
      case DeductFrom.perDiem:
        return Icons.fastfood_rounded;
      case DeductFrom.academics:
        return Icons.school_rounded;
      case DeductFrom.discretionary:
        return Icons.shopping_bag_rounded;
      case DeductFrom.savings:
        return Icons.savings_rounded;
      case DeductFrom.doNotDeduct:
        return Icons.money_off_rounded;
    }
  }

  Color get color {
    switch (this) {
      case DeductFrom.perDiem:
        return const Color(0xFFE87070);
      case DeductFrom.academics:
        return const Color(0xFF9B88E8);
      case DeductFrom.discretionary:
        return AppColors.link;
      case DeductFrom.savings:
        return const Color(0xFF3BBFA3);
      case DeductFrom.doNotDeduct:
        return AppColors.subtitle;
    }
  }

  Map<String, dynamic> toJson() => {'deductFrom': name};

  static DeductFrom fromString(String? s) {
    switch (s) {
      case 'perDiem':
        return DeductFrom.perDiem;
      case 'academics':
        return DeductFrom.academics;
      case 'discretionary':
        return DeductFrom.discretionary;
      case 'savings':
        return DeductFrom.savings;
      default:
        return DeductFrom.doNotDeduct;
    }
  }
}

// ─────────────────────────────────────────────────────────────
// Data models
// ─────────────────────────────────────────────────────────────
enum WalletExpenseStatus { overdue, unpaid, paid }

enum WalletExpenseCategory {
  food,
  transportation,
  bills,
  entertainment,
  shopping,
  others;

  bool get isHighPriority =>
      this == WalletExpenseCategory.bills ||
      this == WalletExpenseCategory.transportation;

  IconData get icon {
    switch (this) {
      case WalletExpenseCategory.food:
        return Icons.restaurant_rounded;
      case WalletExpenseCategory.transportation:
        return Icons.directions_bus_rounded;
      case WalletExpenseCategory.bills:
        return Icons.receipt_long_rounded;
      case WalletExpenseCategory.entertainment:
        return Icons.movie_filter_rounded;
      case WalletExpenseCategory.shopping:
        return Icons.shopping_bag_rounded;
      case WalletExpenseCategory.others:
        return Icons.edit_note_rounded;
    }
  }

  Color get color {
    switch (this) {
      case WalletExpenseCategory.food:
        return const Color(0xFFE87070);
      case WalletExpenseCategory.transportation:
        return AppColors.link;
      case WalletExpenseCategory.bills:
        return const Color(0xFF9B88E8);
      case WalletExpenseCategory.entertainment:
        return const Color(0xFFE8A870);
      case WalletExpenseCategory.shopping:
        return const Color(0xFFF5A623);
      case WalletExpenseCategory.others:
        return AppColors.icon;
    }
  }

  String get label {
    switch (this) {
      case WalletExpenseCategory.food:
        return 'Food';
      case WalletExpenseCategory.transportation:
        return 'Transportation';
      case WalletExpenseCategory.bills:
        return 'Bills';
      case WalletExpenseCategory.entertainment:
        return 'Entertainment';
      case WalletExpenseCategory.shopping:
        return 'Shopping';
      case WalletExpenseCategory.others:
        return 'Others';
    }
  }

  String get uiListLabel => label;
}

WalletExpenseCategory _walletExpenseCategoryFromJson(dynamic raw) {
  if (raw is String) {
    if (raw == 'transport') return WalletExpenseCategory.transportation;
    if (raw == 'other') return WalletExpenseCategory.others;
    for (final v in WalletExpenseCategory.values) {
      if (v.name == raw) return v;
    }
    return WalletExpenseCategory.others;
  }
  final catIndex = (raw as num?)?.toInt() ?? 4;
  // Legacy int layout (5 values): food, transport, school, health, other
  if (catIndex >= 0 && catIndex <= 4) {
    const legacy = <WalletExpenseCategory>[
      WalletExpenseCategory.food,
      WalletExpenseCategory.transportation,
      WalletExpenseCategory.bills,
      WalletExpenseCategory.entertainment,
      WalletExpenseCategory.others,
    ];
    return legacy[catIndex];
  }
  if (catIndex >= 0 && catIndex < WalletExpenseCategory.values.length) {
    return WalletExpenseCategory.values[catIndex];
  }
  return WalletExpenseCategory.others;
}

bool expenseUsesBudgetBucket(WalletExpense e) =>
    e.customBudgetKey != null || e.deductFrom != DeductFrom.doNotDeduct;

class BudgetDeductUi {
  final String label;
  final Color color;
  final IconData icon;
  const BudgetDeductUi(this.label, this.color, this.icon);
}

BudgetDeductUi budgetDeductUiForExpense(WalletExpense e) {
  final key = e.customBudgetKey;
  if (key != null) {
    for (final c in WalletStore.instance.customCategories) {
      if (c['key'] == key) {
        return BudgetDeductUi(
          c['name'] as String? ?? 'Custom',
          Color(c['colorValue'] as int? ?? 0xFF9B88E8),
          IconData(
            c['iconCode'] as int? ?? Icons.folder_rounded.codePoint,
            fontFamily: 'MaterialIcons',
          ),
        );
      }
    }
    return const BudgetDeductUi('Custom', Color(0xFF9B88E8), Icons.folder_rounded);
  }
  return BudgetDeductUi(e.deductFrom.label, e.deductFrom.color, e.deductFrom.icon);
}

bool _budgetCategoryEquals(Map<String, dynamic> a, Map<String, dynamic> b) {
  if (a['type'] != b['type']) return false;
  return a['type'] == 'built-in'
      ? a['deductFrom'] == b['deductFrom']
      : a['key'] == b['key'];
}

enum _WalletSortBy { dueDate, amount, status, category }

class WalletExpense {
  final String id;
  final String name;
  final double amount;
  final String? savingNote;
  final String dateRange;
  final DateTime? dueDate;
  final WalletExpenseStatus status;
  final IconData icon;
  final Color iconColor;
  final WalletExpenseCategory category;
  final DateTime? paidAt;
  final String? taskId;
  final String? eventId;
  /// Which budget bucket this expense is deducted from.
  final DeductFrom deductFrom;
  /// Key for user-added custom budget categories (null for built-in DeductFrom).
  final String? customBudgetKey;
  /// User-defined label for Big Budget Event flow (e.g. "Tuition Fee"); unrelated to [category] chips.
  final String? bigBudgetCategory;

  const WalletExpense({
    required this.id,
    required this.name,
    required this.amount,
    required this.dateRange,
    required this.status,
    required this.icon,
    required this.iconColor,
    this.savingNote,
    this.dueDate,
    this.paidAt,
    this.category = WalletExpenseCategory.others,
    this.taskId,
    this.eventId,
    this.deductFrom = DeductFrom.doNotDeduct,
    this.customBudgetKey,
    this.bigBudgetCategory,
  });

  WalletExpense copyWith({
    String? id,
    String? name,
    double? amount,
    String? savingNote,
    String? dateRange,
    DateTime? dueDate,
    DateTime? paidAt,
    bool clearPaidAt = false,
    WalletExpenseStatus? status,
    IconData? icon,
    Color? iconColor,
    WalletExpenseCategory? category,
    String? taskId,
    bool clearTaskId = false,
    String? eventId,
    bool clearEventId = false,
    DeductFrom? deductFrom,
    String? customBudgetKey,
    bool clearCustomBudgetKey = false,
    String? bigBudgetCategory,
    bool clearBigBudgetCategory = false,
  }) {
    return WalletExpense(
      id:        id        ?? this.id,
      name:      name      ?? this.name,
      amount:    amount    ?? this.amount,
      dateRange: dateRange ?? this.dateRange,
      dueDate:   dueDate   ?? this.dueDate,
      paidAt:    clearPaidAt ? null : (paidAt ?? this.paidAt),
      status:    status    ?? this.status,
      icon:      icon      ?? this.icon,
      iconColor: iconColor ?? this.iconColor,
      savingNote: savingNote ?? this.savingNote,
      category:  category  ?? this.category,
      taskId:    clearTaskId ? null : (taskId ?? this.taskId),
      eventId:   clearEventId ? null : (eventId ?? this.eventId),
      deductFrom: deductFrom ?? this.deductFrom,
      customBudgetKey: clearCustomBudgetKey ? null : (customBudgetKey ?? this.customBudgetKey),
      bigBudgetCategory: clearBigBudgetCategory ? null : (bigBudgetCategory ?? this.bigBudgetCategory),
    );
  }

  Map<String, dynamic> toJson() => {
    'id':        id,
    'name':      name,
    'amount':    amount,
    'dateRange': dateRange,
    'status':    status.index,
    'icon':      icon.codePoint,
    'iconFontFamily': icon.fontFamily,
    'iconColor': iconColor.value,
    'category':  category.name,
    'deductFrom': deductFrom.name,
    if (paidAt != null) 'paidAt': paidAt!.toIso8601String(),
    if (savingNote != null) 'savingNote': savingNote,
    if (dueDate != null) 'dueDate': dueDate!.toIso8601String(),
    if (taskId != null) 'taskId': taskId,
    if (eventId != null) 'eventId': eventId,
    if (customBudgetKey != null) 'customBudgetKey': customBudgetKey,
    if (bigBudgetCategory != null && bigBudgetCategory!.trim().isNotEmpty)
      'bigBudgetCategory': bigBudgetCategory!.trim(),
  };

  factory WalletExpense.fromJson(Map<String, dynamic> json) {
    final statusIndex = (json['status'] as num?)?.toInt() ?? 1;
    final status = WalletExpenseStatus.values[
        statusIndex.clamp(0, WalletExpenseStatus.values.length - 1)];

    DateTime? dueDate;
    final dueDateRaw = json['dueDate'] as String?;
    if (dueDateRaw != null) {
      try { dueDate = DateTime.parse(dueDateRaw); } catch (_) {}
    }

    final category = _walletExpenseCategoryFromJson(json['category']);

    DateTime? paidAt;
    final paidAtRaw = json['paidAt'] as String?;
    if (paidAtRaw != null) {
      try { paidAt = DateTime.parse(paidAtRaw); } catch (_) {}
    }

    final id = json['id'] as String? ??
        '${json['name']}_${json['dateRange']}'.hashCode.toString();

    return WalletExpense(
      id:         id,
      name:       json['name']      as String,
      amount:     (json['amount']   as num).toDouble(),
      dateRange:  json['dateRange'] as String,
      dueDate:    dueDate,
      paidAt:     paidAt,
      status:     status,
      icon:       IconData(
        (json['icon'] as num).toInt(),
        fontFamily: json['iconFontFamily'] as String? ?? 'MaterialIcons',
      ),
      iconColor:  Color((json['iconColor'] as num).toInt()),
      savingNote: json['savingNote'] as String?,
      category:   category,
      taskId:     json['taskId']  as String?,
      eventId:    json['eventId'] as String?,
      deductFrom: DeductFrom.fromString(json['deductFrom'] as String?),
      customBudgetKey: json['customBudgetKey'] as String?,
      bigBudgetCategory: json['bigBudgetCategory'] as String?,
    );
  }
}

// ─────────────────────────────────────────────────────────────
// WalletSheet
// ─────────────────────────────────────────────────────────────
class WalletSheet extends StatefulWidget {
  final ScrollController scrollController;

  final double dailyAllowance;
  final double savings;
  final double monthlyBudget;
  final double budgetUsed;

  final List<WalletExpense> upcoming;
  final List<WalletExpense> recent;
  final List<SavingsEntry> savingsLog;

  final void Function(int index)? onTogglePaid;
  final void Function(int index)? onDeleteExpense;
  final void Function(double amount, String? note)? onAddToSavings;
  final void Function(double amount, String? note)? onWithdrawFromSavings;
  final VoidCallback? onClearSavingsLog;
  final void Function(WalletExpense expense)? onAddExpense;

  const WalletSheet({
    super.key,
    required this.scrollController,
    required this.dailyAllowance,
    required this.savings,
    required this.monthlyBudget,
    required this.budgetUsed,
    required this.upcoming,
    required this.recent,
    required this.savingsLog,
    this.onTogglePaid,
    this.onDeleteExpense,
    this.onAddToSavings,
    this.onWithdrawFromSavings,
    this.onClearSavingsLog,
    this.onAddExpense,
  });

  @override
  State<WalletSheet> createState() => _WalletSheetState();
}

class _WalletSheetState extends State<WalletSheet> {
  static const double _headerHeight = 148.0;

  static String _categorySortKey(WalletExpense e) {
    final t = e.bigBudgetCategory?.trim();
    if (t != null && t.isNotEmpty) return t.toLowerCase();
    return e.category.uiListLabel;
  }
_WalletSortBy _upcomingSort = _WalletSortBy.dueDate;
  _WalletSortBy _recentSort   = _WalletSortBy.dueDate;

  @override
  void initState() {
    super.initState();
    WalletStore.instance.addListener(_onStoreChanged);
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WalletStore.instance.removeListener(_onStoreChanged);
    super.dispose();
  }

  List<WalletExpense> _sorted(List<WalletExpense> list, _WalletSortBy sort) {
    final copy = List<WalletExpense>.from(list);
    switch (sort) {
      case _WalletSortBy.dueDate:
        copy.sort((a, b) {
          if (a.dueDate == null && b.dueDate == null) return 0;
          if (a.dueDate == null) return 1;
          if (b.dueDate == null) return -1;
          return a.dueDate!.compareTo(b.dueDate!);
        });
      case _WalletSortBy.amount:
        copy.sort((a, b) => b.amount.compareTo(a.amount));
      case _WalletSortBy.status:
        const order = {
          WalletExpenseStatus.overdue: 0,
          WalletExpenseStatus.unpaid:  1,
          WalletExpenseStatus.paid:    2,
        };
        copy.sort((a, b) => order[a.status]!.compareTo(order[b.status]!));
      case _WalletSortBy.category:
        copy.sort((a, b) => _categorySortKey(a).compareTo(_categorySortKey(b)));
    }
    return copy;
  }

  String _sortLabel(_WalletSortBy s) {
    switch (s) {
      case _WalletSortBy.dueDate:  return 'Due Date';
      case _WalletSortBy.amount:   return 'Amount';
      case _WalletSortBy.status:   return 'Status';
      case _WalletSortBy.category: return 'Category';
    }
  }

  void _showSortSheet({
    required _WalletSortBy current,
    required ValueChanged<_WalletSortBy> onChanged,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _WalletSortSheet(
        currentSort: current,
        onSortChanged: (s) {
          setState(() => onChanged(s));
          Navigator.pop(context);
        },
      ),
    );
  }

void _openAddExpense() {
    if (widget.onAddExpense == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddExpenseSheet(onAdd: widget.onAddExpense!),
    );
  }

  void _openBigBudgetEvent() {
    if (widget.onAddExpense == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _BigBudgetEventSheet(
        onAdd: widget.onAddExpense!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allExpenses = WalletStore.instance.expenses;
    final sortedUpcoming = _sorted([
      for (int i = 0; i < allExpenses.length; i++)
        if (allExpenses[i].status == WalletExpenseStatus.unpaid ||
            allExpenses[i].status == WalletExpenseStatus.overdue)
          IndexedExpense(expense: allExpenses[i], storeIndex: i),
    ], _upcomingSort);
    final sortedRecent = _sorted([
      for (int i = 0; i < allExpenses.length; i++)
        IndexedExpense(expense: allExpenses[i], storeIndex: i),
    ], _recentSort);

    return CustomScrollView(
      controller: widget.scrollController,
      physics: const ClampingScrollPhysics(
      ),
      slivers: [
     // header removed

     // Upcoming Expenses removed

        // ── Recent Expenses ────────────────────────────────
        SliverToBoxAdapter(child: const SizedBox(height: 20)),
        SliverToBoxAdapter(
          child: _SheetSectionHeader(
            title: 'Recent Expenses',
            sortLabel: _sortLabel(_recentSort),
            onSort: widget.recent.isNotEmpty
                ? () => _showSortSheet(
                    current: _recentSort,
                    onChanged: (s) => _recentSort = s,
                  )
                : null,
          ),
        ),
        SliverToBoxAdapter(child: const SizedBox(height: 8)),

        if (sortedRecent.isEmpty)
          SliverToBoxAdapter(
            child: _SheetEmptyState(
              icon: Icons.receipt_long_rounded,
              message: 'No recent expenses',
            ),
          )
        else
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, i) {
                final item = sortedRecent[i];
                final idx  = item is IndexedExpense ? item.storeIndex : i;
                return _ExpenseItem(
                  expense: item,
                  onTogglePaid: widget.onTogglePaid != null
                      ? () => widget.onTogglePaid!(idx)
                      : null,
                  onDelete: widget.onDeleteExpense != null
                      ? () => widget.onDeleteExpense!(idx)
                      : null,
                );
              },
              childCount: sortedRecent.length,
            ),
          ),

        // ── Savings Log ────────────────────────────────────
        SliverToBoxAdapter(child: const SizedBox(height: 20)),
        SliverToBoxAdapter(
          child: Builder(
            builder: (context) => _SheetSectionHeader(
              title: 'Savings Log',
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.onClearSavingsLog != null && widget.savingsLog.isNotEmpty)
                    GestureDetector(
                      onTap: () async {
                        final confirmed = await showModalBottomSheet<bool>(
                          context: context,
                          backgroundColor: Colors.transparent,
                          isScrollControlled: true,
                          builder: (ctx) => Container(
                            margin: const EdgeInsets.fromLTRB(12, 0, 12, 28),
                            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                            decoration: BoxDecoration(
                              color: AppColors.bgDeep,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 36, height: 4,
                                  margin: const EdgeInsets.only(bottom: 20),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.18),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                Container(
                                  width: 52, height: 52,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE87070).withOpacity(0.14),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: const Color(0xFFE87070).withOpacity(0.3), width: 1.5),
                                  ),
                                  child: const Icon(Icons.delete_sweep_rounded, color: Color(0xFFE87070), size: 24),
                                ),
                                const SizedBox(height: 16),
                                const Text('Clear Savings Log?',
                                    style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 8),
                                Text(
                                  'All log entries will be removed. Your total savings amount won\'t be affected.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 13, height: 1.45),
                                ),
                                const SizedBox(height: 24),
                                Row(
                                  children: [
                                    Expanded(
                                      child: SizedBox(
                                        height: 50,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(14),
                                            color: Colors.white.withOpacity(0.08),
                                            border: Border.all(color: Colors.white.withOpacity(0.12)),
                                          ),
                                          child: Material(
                                            color: Colors.transparent,
                                            child: InkWell(
                                              borderRadius: BorderRadius.circular(14),
                                              onTap: () => Navigator.pop(ctx, false),
                                              child: const Center(child: Text('Cancel', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500))),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: SizedBox(
                                        height: 50,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(14),
                                            gradient: const LinearGradient(colors: [Color(0xFFE87070), Color(0xFFD45F5F)]),
                                            boxShadow: [BoxShadow(color: const Color(0xFFE87070).withOpacity(0.35), blurRadius: 12, offset: const Offset(0, 4))],
                                          ),
                                          child: Material(
                                            color: Colors.transparent,
                                            child: InkWell(
                                              borderRadius: BorderRadius.circular(14),
                                              onTap: () => Navigator.pop(ctx, true),
                                              child: const Center(child: Text('Clear', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold))),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                        if (confirmed == true) widget.onClearSavingsLog!();
                      },
                      child: Row(
                        children: [
                          Text('Clear', style: TextStyle(color: AppColors.icon, fontSize: 12, fontWeight: FontWeight.w500)),
                          const SizedBox(width: 3),
                          Icon(Icons.delete_sweep_rounded, color: AppColors.icon, size: 16),
                        ],
                      ),
                    ),
                  if (widget.onClearSavingsLog != null && widget.savingsLog.isNotEmpty &&
                      widget.onAddToSavings != null)
                    const SizedBox(width: 12),
                  if (widget.onWithdrawFromSavings != null && widget.savings > 0)
                    GestureDetector(
                      onTap: () {
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Colors.transparent,
                          builder: (_) => _WithdrawSheet(
                            savings: widget.savings,
                            onWithdraw: (amount, note) {
                              widget.onWithdrawFromSavings!(amount, note);
                            },
                          ),
                        );
                      },
                      child: const Row(
                        children: [
                          Text('Withdraw', style: TextStyle(color: Color(0xFF9B88E8), fontSize: 12, fontWeight: FontWeight.w600)),
                          SizedBox(width: 3),
                          Icon(Icons.arrow_circle_down_rounded, color: Color(0xFF9B88E8), size: 16),
                        ],
                      ),
                    ),
                  if (widget.onWithdrawFromSavings != null && widget.savings > 0 &&
                      widget.onAddToSavings != null)
                    const SizedBox(width: 12),
                  if (widget.onAddToSavings != null)
                    GestureDetector(
                      onTap: () {
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Colors.transparent,
                          builder: (_) => _AddSavingsSheet(onAdd: widget.onAddToSavings!),
                        );
                      },
                      child: const Row(
                        children: [
                          Text('Add', style: TextStyle(color: Color(0xFF3BBFA3), fontSize: 12, fontWeight: FontWeight.w600)),
                          SizedBox(width: 3),
                          Icon(Icons.add_circle_rounded, color: Color(0xFF3BBFA3), size: 18),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(child: const SizedBox(height: 8)),

        if (widget.savingsLog.isEmpty)
          SliverToBoxAdapter(
            child: _SheetEmptyState(
              icon: Icons.savings_rounded,
              message: 'No savings recorded yet',
            ),
          )
        else
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, i) {
                final entry = widget.savingsLog[widget.savingsLog.length - 1 - i];
                return _SavingsLogItem(entry: entry);
              },
              childCount: widget.savingsLog.length,
            ),
          ),

        SliverToBoxAdapter(child: const SizedBox(height: 80)),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Add Expense button
// ─────────────────────────────────────────────────────────────
class _AddExpenseButton extends StatefulWidget {
  final VoidCallback onTap;
  const _AddExpenseButton({required this.onTap});

  @override
  State<_AddExpenseButton> createState() => _AddExpenseButtonState();
}

class _AddExpenseButtonState extends State<_AddExpenseButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: _pressed
              ? AppColors.accent.withOpacity(0.18)
              : AppColors.accent.withOpacity(0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _pressed
                ? AppColors.accent.withOpacity(0.7)
                : AppColors.accent.withOpacity(0.35),
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 34, height: 34,
              decoration: BoxDecoration(
                color: AppColors.accent.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.receipt_long_rounded, color: AppColors.accent, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Add Expense',
                      style: TextStyle(color: AppColors.bg, fontSize: 14, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 1),
                  Text('Log a daily expense',
                      style: TextStyle(color: AppColors.icon, fontSize: 11)),
                ],
              ),
            ),
            Icon(Icons.add_rounded, color: AppColors.accent.withOpacity(0.8), size: 20),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Big Budget Event button
// ─────────────────────────────────────────────────────────────
class _BigBudgetEventButton extends StatefulWidget {
  final VoidCallback onTap;
  const _BigBudgetEventButton({required this.onTap});

  @override
  State<_BigBudgetEventButton> createState() => _BigBudgetEventButtonState();
}

class _BigBudgetEventButtonState extends State<_BigBudgetEventButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: _pressed
              ? const Color(0xFFF5A623).withOpacity(0.14)
              : const Color(0xFFF5A623).withOpacity(0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _pressed
                ? const Color(0xFFF5A623).withOpacity(0.6)
                : const Color(0xFFF5A623).withOpacity(0.30),
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 34, height: 34,
              decoration: BoxDecoration(
                color: const Color(0xFFF5A623).withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.bolt_rounded, color: Color(0xFFF5A623), size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Big Budget Event',
                      style: TextStyle(color: AppColors.bg, fontSize: 14, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 1),
                  Text('Log a one-time large expense',
                      style: TextStyle(color: AppColors.icon, fontSize: 11)),
                ],
              ),
            ),
            Icon(Icons.add_rounded, color: const Color(0xFFF5A623).withOpacity(0.8), size: 20),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Add Expense sheet (simple daily expense)
// ─────────────────────────────────────────────────────────────
class _AddExpenseSheet extends StatefulWidget {
  final void Function(WalletExpense expense) onAdd;
  const _AddExpenseSheet({required this.onAdd});

  @override
  State<_AddExpenseSheet> createState() => _AddExpenseSheetState();
}

class _AddExpenseSheetState extends State<_AddExpenseSheet> {
  final _nameController   = TextEditingController();
  final _amountController = TextEditingController();
  final _noteController   = TextEditingController();
  final _othersDetailController = TextEditingController();

  late WalletExpenseCategory _category;
  Map<String, dynamic>? _selectedBudgetCategory;
  DateTime?             _dueDate;

  String? _nameError;
  String? _amountError;
  String? _othersTypeError;

  Map<String, dynamic>? _resolveBudgetBucket() {
    final cats = WalletStore.instance.deductFromPickerCategories;
    if (cats.isEmpty) return null;
    final sel = _selectedBudgetCategory;
    if (sel != null && cats.any((c) => _budgetCategoryEquals(c, sel))) return sel;
    return cats.first;
  }

  @override
  void initState() {
    super.initState();
    _category = WalletExpenseCategory.transportation;
    _selectedBudgetCategory = _resolveBudgetBucket();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    _othersDetailController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.dark(
            primary: AppColors.accent,
            onPrimary: Colors.black,
            surface: AppColors.bgDeep,
            onSurface: Colors.white,
          ),
          dialogBackgroundColor: AppColors.bgDeep,
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  void _submit() {
    final amount = double.tryParse(_amountController.text.trim());
    bool valid   = true;

    final isOthers = _category == WalletExpenseCategory.others;
    final name = isOthers
        ? _othersDetailController.text.trim()
        : _nameController.text.trim();

    if (!isOthers && name.isEmpty) {
      setState(() => _nameError = 'Enter a name');
      valid = false;
    }
    if (isOthers && name.isEmpty) {
      setState(() => _othersTypeError = 'Describe this expense');
      valid = false;
    } else if (!isOthers) {
      setState(() => _othersTypeError = null);
    }
    if (amount == null || amount <= 0) {
      setState(() => _amountError = 'Enter a valid amount');
      valid = false;
    }
    if (!valid) return;

    final bucket = _resolveBudgetBucket();

    final now = DateTime.now();
    final dateLabel = _dueDate != null
        ? '${_dueDate!.day}/${_dueDate!.month}/${_dueDate!.year}'
        : '${now.day}/${now.month}/${now.year}';

   final expense = WalletExpense(
      id:        '${now.millisecondsSinceEpoch}',
      name:      name,
      amount:    amount!,
      dateRange: dateLabel,
      dueDate:   _dueDate,
      status:    WalletExpenseStatus.unpaid,
      icon:      _category.icon,
      iconColor: _category.color,
      category:  _category,
      deductFrom: bucket != null && bucket['type'] == 'built-in'
          ? bucket['deductFrom'] as DeductFrom
          : DeductFrom.doNotDeduct,
      customBudgetKey: bucket != null && bucket['type'] == 'custom'
          ? bucket['key'] as String
          : null,
      savingNote: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
    );

    Navigator.pop(context);
    widget.onAdd(expense);
  }

  InputDecoration _inputDecoration({required String hint, String? errorText, Widget? prefix}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: AppColors.text.withOpacity(0.22), fontSize: 14),
      prefixIcon: prefix != null ? Padding(padding: const EdgeInsets.only(left: 14, right: 8), child: prefix) : null,
      prefixIconConstraints: prefix != null ? const BoxConstraints(minWidth: 0, minHeight: 0) : null,
      errorText: errorText,
      errorStyle: const TextStyle(color: Color(0xFFE87070), fontSize: 11),
      filled: true,
      fillColor: AppColors.text.withOpacity(0.05),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: AppColors.accent, width: 1.5)),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFFE87070))),
      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFFE87070))),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: Container(
        margin: EdgeInsets.fromLTRB(12, 0, 12, 24 + mq.padding.bottom),
        decoration: BoxDecoration(
          color: AppColors.bgDeep,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: AppColors.accent.withOpacity(0.25)),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.45), blurRadius: 40, offset: const Offset(0, -4))],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 36, height: 4, margin: const EdgeInsets.only(top: 12),
                  decoration: BoxDecoration(color: Colors.white.withOpacity(0.18), borderRadius: BorderRadius.circular(2))),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
                child: Row(children: [
                  Container(width: 42, height: 42,
                    decoration: BoxDecoration(color: AppColors.accent.withOpacity(0.14), shape: BoxShape.circle, border: Border.all(color: AppColors.accent.withOpacity(0.3), width: 1.5)),
                    child: Icon(Icons.receipt_long_rounded, color: AppColors.accent, size: 21)),
                  const SizedBox(width: 13),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Add Expense', style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.bold)),
                    Text('Log a daily expense', style: TextStyle(color: AppColors.text.withOpacity(0.4), fontSize: 12)),
                  ]),
                  const Spacer(),
                  GestureDetector(onTap: () => Navigator.pop(context),
                    child: Container(width: 32, height: 32, decoration: BoxDecoration(color: AppColors.text.withOpacity(0.07), shape: BoxShape.circle),
                      child: Icon(Icons.close_rounded, color: AppColors.text.withOpacity(0.5), size: 17))),
                ]),
              ),
              const SizedBox(height: 16),
              Divider(height: 1, color: AppColors.text.withOpacity(0.07)),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (_category != WalletExpenseCategory.others) ...[
                    _FieldLabel(icon: Icons.label_rounded, label: 'Expense Name'),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _nameController,
                      style: TextStyle(color: AppColors.text, fontSize: 15),
                      textCapitalization: TextCapitalization.words,
                      onChanged: (_) { if (_nameError != null) setState(() => _nameError = null); },
                      decoration: _inputDecoration(hint: 'e.g. Lunch, Jeepney fare', errorText: _nameError),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_category == WalletExpenseCategory.others) ...[
                    _FieldLabel(icon: Icons.edit_note_rounded, label: 'Specify type'),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _othersDetailController,
                      style: TextStyle(color: AppColors.text, fontSize: 15),
                      textCapitalization: TextCapitalization.words,
                      onChanged: (_) { if (_othersTypeError != null) setState(() => _othersTypeError = null); },
                      decoration: _inputDecoration(hint: 'e.g. Printer Ink', errorText: _othersTypeError),
                    ),
                    const SizedBox(height: 16),
                  ],
                  _FieldLabel(icon: Icons.attach_money_rounded, label: 'Amount'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600),
                    onChanged: (_) { if (_amountError != null) setState(() => _amountError = null); },
                    decoration: _inputDecoration(
                      hint: '0.00',
                      errorText: _amountError,
                      prefix: Text('₱', style: TextStyle(color: AppColors.accent, fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _FieldLabel(icon: Icons.category_rounded, label: 'Category'),
                  const SizedBox(height: 8),
                  _CategoryPicker(
                    selected: _category,
                    onChanged: (c) => setState(() {
                      _category = c;
                      _nameError = null;
                      _othersTypeError = null;
                    }),
                  ),
                  const SizedBox(height: 16),
                 _FieldLabel(icon: Icons.account_balance_wallet_rounded, label: 'Deduct From'),
                  const SizedBox(height: 8),
                  ListenableBuilder(
                    listenable: WalletStore.instance,
                    builder: (context, _) {
                      final effective = _resolveBudgetBucket();
                      return _BudgetBucketPicker(
                        selected: effective,
                        onChanged: (m) => setState(() => _selectedBudgetCategory = m),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  _FieldLabel(icon: Icons.calendar_today_rounded, label: 'Due Date', optional: true),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: _pickDate,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      decoration: BoxDecoration(
                        color: AppColors.text.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: _dueDate != null ? AppColors.accent.withOpacity(0.5) : AppColors.text.withOpacity(0.10)),
                      ),
                      child: Row(children: [
                        Icon(Icons.calendar_today_rounded, size: 16, color: _dueDate != null ? AppColors.accent : AppColors.text.withOpacity(0.3)),
                        const SizedBox(width: 10),
                        Expanded(child: Text(
                          _dueDate != null ? '${_dueDate!.day}/${_dueDate!.month}/${_dueDate!.year}' : 'Set due date (optional)',
                          style: TextStyle(color: _dueDate != null ? AppColors.text : AppColors.text.withOpacity(0.3), fontSize: 14),
                        )),
                        if (_dueDate != null)
                          GestureDetector(
                            onTap: () => setState(() => _dueDate = null),
                            child: Icon(Icons.close_rounded, size: 16, color: AppColors.text.withOpacity(0.35)),
                          ),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _FieldLabel(icon: Icons.notes_rounded, label: 'Note', optional: true),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _noteController,
                    style: TextStyle(color: AppColors.text, fontSize: 14),
                    textCapitalization: TextCapitalization.sentences,
                    decoration: _inputDecoration(hint: 'e.g. Bought lunch at canteen'),
                  ),
                ]),
              ),
              Container(
                decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.text.withOpacity(0.07)))),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                child: SizedBox(
                  width: double.infinity, height: 50,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: AppColors.accent,
                      boxShadow: [BoxShadow(color: AppColors.accent.withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 4))],
                    ),
                    child: Material(color: Colors.transparent, child: InkWell(
                      borderRadius: BorderRadius.circular(14), onTap: _submit,
                      child: Center(child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.receipt_long_rounded, color: AppColors.bg, size: 18),
                        const SizedBox(width: 7),
                        Text('Add Expense', style: TextStyle(color: AppColors.bg, fontSize: 15, fontWeight: FontWeight.bold)),
                      ])),
                    )),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Big Budget Event sheet
// ─────────────────────────────────────────────────────────────
class _BigBudgetEventSheet extends StatefulWidget {
  final void Function(WalletExpense expense) onAdd;
  const _BigBudgetEventSheet({required this.onAdd});

  @override
  State<_BigBudgetEventSheet> createState() => _BigBudgetEventSheetState();
}

class _BigBudgetEventSheetState extends State<_BigBudgetEventSheet> {
  final _nameController = TextEditingController();
  final _eventCategoryController = TextEditingController();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  Map<String, dynamic>? _selectedBudgetCategory;
  DateTime?             _dueDate;
  DateTime?             _deadline;

  String? _nameError;
  String? _eventCategoryError;
  String? _amountError;

  static const _amber = Color(0xFFF5A623);

  Map<String, dynamic>? _resolveBudgetBucket() {
    final cats = WalletStore.instance.deductFromPickerCategories;
    if (cats.isEmpty) return null;
    final sel = _selectedBudgetCategory;
    if (sel != null && cats.any((c) => _budgetCategoryEquals(c, sel))) return sel;
    return cats.first;
  }

  @override
  void initState() {
    super.initState();
    _selectedBudgetCategory = _resolveBudgetBucket();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _eventCategoryController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isDeadline) async {
    final now = DateTime.now();
    final initial = isDeadline ? (_deadline ?? now) : (_dueDate ?? now);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now,
      lastDate: DateTime(now.year + 3),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.dark(
            primary: _amber,
            onPrimary: Colors.black,
            surface: AppColors.bgDeep,
            onSurface: Colors.white,
          ),
          dialogBackgroundColor: AppColors.bgDeep,
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        if (isDeadline) {
          _deadline = picked;
        } else {
          _dueDate = picked;
        }
      });
    }
  }

  /// Recommended daily savings to reach goal by deadline.
  String _dailySavingsRecommendation() {
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0 || _deadline == null) return '';
    final now = DateTime.now();
    final days = _deadline!.difference(DateTime(now.year, now.month, now.day)).inDays;
    if (days <= 0) return '';
    final daily = amount / days;
    return '₱${daily.toStringAsFixed(2)}/day to reach goal';
  }

  void _submit() {
    final amount = double.tryParse(_amountController.text.trim());
    bool valid   = true;

    final name = _nameController.text.trim();
    final eventCategory = _eventCategoryController.text.trim();

    if (name.isEmpty) {
      setState(() => _nameError = 'Enter a name for this expense');
      valid = false;
    }
    if (eventCategory.isEmpty) {
      setState(() => _eventCategoryError = 'Describe the type of big budget event');
      valid = false;
    }
    if (amount == null || amount <= 0) {
      setState(() => _amountError = 'Enter a valid amount');
      valid = false;
    }
    if (!valid) return;

    final bucket = _resolveBudgetBucket();

    final now       = DateTime.now();
    final dateLabel = _dueDate != null
        ? '${_dueDate!.day}/${_dueDate!.month}/${_dueDate!.year}'
        : '${now.day}/${now.month}/${now.year}';

    final expense = WalletExpense(
      id:        '${now.millisecondsSinceEpoch}',
      name:      name,
      amount:    amount!,
      dateRange: dateLabel,
      dueDate:   _deadline ?? _dueDate,
      status:    WalletExpenseStatus.unpaid,
      icon:      Icons.bolt_rounded,
      iconColor: _amber,
      category:  WalletExpenseCategory.others,
      deductFrom: bucket != null && bucket['type'] == 'built-in'
          ? bucket['deductFrom'] as DeductFrom
          : DeductFrom.doNotDeduct,
      customBudgetKey: bucket != null && bucket['type'] == 'custom'
          ? bucket['key'] as String
          : null,
      bigBudgetCategory: eventCategory,
      savingNote: _noteController.text.trim().isEmpty
          ? null
          : _noteController.text.trim(),
    );

    Navigator.pop(context);
    widget.onAdd(expense);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final rec = _dailySavingsRecommendation();

    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: Container(
        margin: EdgeInsets.fromLTRB(12, 0, 12, 24 + mq.padding.bottom),
        decoration: BoxDecoration(
          color: AppColors.bgDeep,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: _amber.withOpacity(0.25)),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.45), blurRadius: 40, offset: const Offset(0, -4)),
            BoxShadow(color: _amber.withOpacity(0.08), blurRadius: 40, spreadRadius: -4),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36, height: 4,
                margin: const EdgeInsets.only(top: 12),
                decoration: BoxDecoration(color: Colors.white.withOpacity(0.18), borderRadius: BorderRadius.circular(2)),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
                child: Row(
                  children: [
                    Container(
                      width: 42, height: 42,
                      decoration: BoxDecoration(
                        color: _amber.withOpacity(0.14),
                        shape: BoxShape.circle,
                        border: Border.all(color: _amber.withOpacity(0.3), width: 1.5),
                      ),
                      child: const Icon(Icons.bolt_rounded, color: _amber, size: 22),
                    ),
                    const SizedBox(width: 13),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Big Budget Event',
                            style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.bold)),
                        Text('One-time large expense with savings goal',
                            style: TextStyle(color: AppColors.text.withOpacity(0.4), fontSize: 12)),
                      ],
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 32, height: 32,
                        decoration: BoxDecoration(color: AppColors.text.withOpacity(0.07), shape: BoxShape.circle),
                        child: Icon(Icons.close_rounded, color: AppColors.text.withOpacity(0.5), size: 17),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
              Divider(height: 1, color: AppColors.text.withOpacity(0.07)),

              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _FieldLabel(icon: Icons.label_rounded, label: 'Event Name'),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _nameController,
                      style: TextStyle(color: AppColors.text, fontSize: 15),
                      textCapitalization: TextCapitalization.words,
                      onChanged: (_) { if (_nameError != null) setState(() => _nameError = null); },
                      decoration: _inputDecoration(hint: 'e.g. Spring enrollment, Summer trip', accentColor: _amber, errorText: _nameError),
                    ),
                    const SizedBox(height: 16),

                    // Amount
                    _FieldLabel(icon: Icons.attach_money_rounded, label: 'Amount'),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600),
                      onChanged: (_) {
                        if (_amountError != null) setState(() => _amountError = null);
                        setState(() {}); // refresh recommendation
                      },
                      decoration: _inputDecoration(
                        hint: 'e.g. 5000.00',
                        accentColor: _amber,
                        errorText: _amountError,
                        prefix: Text('₱', style: TextStyle(color: _amber, fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                    ),

                    const SizedBox(height: 16),

                    _FieldLabel(icon: Icons.edit_note_rounded, label: 'Big Budget Event Category'),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _eventCategoryController,
                      style: TextStyle(color: AppColors.text, fontSize: 15),
                      textCapitalization: TextCapitalization.words,
                      onChanged: (_) {
                        if (_eventCategoryError != null) setState(() => _eventCategoryError = null);
                      },
                      decoration: _inputDecoration(
                        hint: 'e.g. Tuition Fee, New Laptop, Vacation Trip',
                        accentColor: _amber,
                        errorText: _eventCategoryError,
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Deduct from
                  _FieldLabel(icon: Icons.account_balance_wallet_rounded, label: 'Deduct From'),
                    const SizedBox(height: 8),
                    ListenableBuilder(
                      listenable: WalletStore.instance,
                      builder: (context, _) {
                        final effective = _resolveBudgetBucket();
                        return _BudgetBucketPicker(
                          selected: effective,
                          onChanged: (m) => setState(() => _selectedBudgetCategory = m),
                        );
                      },
                    ),

                    const SizedBox(height: 16),

                    // Deadline (savings goal)
                    Row(
                      children: [
                        _FieldLabel(icon: Icons.flag_rounded, label: 'Goal Deadline'),
                        const SizedBox(width: 6),
                        Text('recommended', style: TextStyle(color: AppColors.text.withOpacity(0.25), fontSize: 10, fontStyle: FontStyle.italic)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: () => _pickDate(true),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                        decoration: BoxDecoration(
                          color: AppColors.text.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: _deadline != null ? _amber.withOpacity(0.5) : AppColors.text.withOpacity(0.10),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.flag_rounded, size: 16,
                                color: _deadline != null ? _amber : AppColors.text.withOpacity(0.3)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _deadline != null
                                        ? '${_deadline!.day}/${_deadline!.month}/${_deadline!.year}'
                                        : 'Set savings goal deadline (optional)',
                                    style: TextStyle(
                                      color: _deadline != null ? AppColors.text : AppColors.text.withOpacity(0.3),
                                      fontSize: 14,
                                    ),
                                  ),
                                  if (rec.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(rec,
                                        style: TextStyle(color: _amber, fontSize: 11, fontWeight: FontWeight.w600)),
                                  ],
                                ],
                              ),
                            ),
                            if (_deadline != null)
                              GestureDetector(
                                onTap: () => setState(() { _deadline = null; }),
                                child: Icon(Icons.close_rounded, size: 16, color: AppColors.text.withOpacity(0.35)),
                              ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Note
                    _FieldLabel(icon: Icons.notes_rounded, label: 'Note', optional: true),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _noteController,
                      style: TextStyle(color: AppColors.text, fontSize: 14),
                      textCapitalization: TextCapitalization.sentences,
                      decoration: _inputDecoration(hint: 'e.g. Pay to registrar by Friday', accentColor: _amber),
                    ),
                  ],
                ),
              ),

              Container(
                decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.text.withOpacity(0.07)))),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                child: SizedBox(
                  width: double.infinity, height: 50,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: const LinearGradient(colors: [Color(0xFFF5A623), Color(0xFFD48B0F)]),
                      boxShadow: [BoxShadow(color: _amber.withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 4))],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: _submit,
                        child: const Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.bolt_rounded, color: Colors.white, size: 18),
                              SizedBox(width: 7),
                              Text('Add Big Budget Event',
                                  style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 0.3)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required Color accentColor,
    String? errorText,
    Widget? prefix,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: AppColors.text.withOpacity(0.22), fontSize: 14, fontWeight: FontWeight.w500),
      prefixIcon: prefix != null
          ? Padding(padding: const EdgeInsets.only(left: 14, right: 8), child: prefix)
          : null,
      prefixIconConstraints: prefix != null ? const BoxConstraints(minWidth: 0, minHeight: 0) : null,
      errorText: errorText,
      errorStyle: const TextStyle(color: Color(0xFFE87070), fontSize: 11),
      filled: true,
      fillColor: AppColors.text.withOpacity(0.05),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: accentColor, width: 1.5)),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFFE87070))),
      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFFE87070))),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Budget bucket picker (built-in + custom, positive balance only)
// ─────────────────────────────────────────────────────────────
class _BudgetBucketPicker extends StatelessWidget {
  final Map<String, dynamic>? selected;
  final ValueChanged<Map<String, dynamic>?> onChanged;

  const _BudgetBucketPicker({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: WalletStore.instance,
      builder: (context, _) {
        final cats = WalletStore.instance.deductFromPickerCategories;
        if (cats.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              'No budget buckets with available balance.',
              style: TextStyle(color: AppColors.text.withOpacity(0.45), fontSize: 12),
            ),
          );
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: cats.map((cat) {
              final isSel =
                  selected != null && _budgetCategoryEquals(cat, selected!);
              final color = cat['type'] == 'built-in'
                  ? (cat['deductFrom'] as DeductFrom).color
                  : Color((cat['colorValue'] as num?)?.toInt() ?? 0xFF9B88E8);
              final icon = cat['type'] == 'built-in'
                  ? (cat['deductFrom'] as DeductFrom).icon
                  : IconData(
                      (cat['iconCode'] as num?)?.toInt() ??
                          Icons.folder_rounded.codePoint,
                      fontFamily: 'MaterialIcons',
                    );
              final name = cat['name'] as String;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => onChanged(cat),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 130),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSel
                          ? color.withOpacity(0.18)
                          : AppColors.text.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSel
                            ? color.withOpacity(0.55)
                            : AppColors.text.withOpacity(0.10),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon,
                            size: 14,
                            color: isSel ? color : AppColors.text.withOpacity(0.4)),
                        const SizedBox(width: 6),
                        Text(
                          name,
                          style: TextStyle(
                            color: isSel
                                ? color
                                : AppColors.text.withOpacity(0.5),
                            fontSize: 12,
                            fontWeight:
                                isSel ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Category picker
// ─────────────────────────────────────────────────────────────
class _CategoryPicker extends StatelessWidget {
  final WalletExpenseCategory selected;
  final ValueChanged<WalletExpenseCategory> onChanged;

  const _CategoryPicker({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: WalletExpenseCategory.values.map((cat) {
          final isSelected = cat == selected;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () => onChanged(cat),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 130),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? cat.color.withOpacity(0.18) : AppColors.text.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected ? cat.color.withOpacity(0.55) : AppColors.text.withOpacity(0.10),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(cat.icon, size: 14,
                        color: isSelected ? cat.color : AppColors.text.withOpacity(0.4)),
                    const SizedBox(width: 6),
                    Text(cat.label,
                        style: TextStyle(
                          color: isSelected ? cat.color : AppColors.text.withOpacity(0.5),
                          fontSize: 12,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        )),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Field label
// ─────────────────────────────────────────────────────────────
class _FieldLabel extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool optional;

  const _FieldLabel({required this.icon, required this.label, this.optional = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppColors.subtitle, size: 12),
        const SizedBox(width: 5),
        Text(label,
            style: TextStyle(color: AppColors.subtitle, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
        if (optional) ...[
          const SizedBox(width: 6),
          Text('optional', style: TextStyle(color: AppColors.text.withOpacity(0.25), fontSize: 10, fontStyle: FontStyle.italic)),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Pinned header
// ─────────────────────────────────────────────────────────────
class _WalletSheetHeader extends StatelessWidget {
  final double dailyAllowance;
  final double savings;
  final double monthlyBudget;
  final double budgetUsed;
  final int upcomingCount;
  final void Function(double, String?)? onAddToSavings;

  const _WalletSheetHeader({
    required this.dailyAllowance,
    required this.savings,
    required this.monthlyBudget,
    required this.budgetUsed,
    required this.upcomingCount,
    this.onAddToSavings,
  });

  void _showAddSavingsDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddSavingsSheet(onAdd: onAddToSavings!),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: Container(
            width: 40, height: 4,
            margin: const EdgeInsets.only(top: 12, bottom: 16),
            decoration: BoxDecoration(color: Colors.grey.withOpacity(0.3), borderRadius: BorderRadius.circular(2)),
          ),
        ),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Wallet', style: TextStyle(color: AppColors.bg, fontSize: 20, fontWeight: FontWeight.bold)),
              if (upcomingCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.link.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text('$upcomingCount upcoming',
                      style: TextStyle(color: AppColors.link, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ),

        const SizedBox(height: 4),
        Divider(height: 1, indent: 20, endIndent: 20, color: AppColors.lightFill),
        const SizedBox(height: 8),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              _CompactStat(
                icon: Icons.credit_card_rounded,
                iconColor: AppColors.link,
                label: 'Daily Allowance',
                value: '₱${dailyAllowance.toStringAsFixed(2)}',
              ),
              const SizedBox(width: 8),
              _CompactStat(
                icon: Icons.savings_rounded,
                iconColor: const Color(0xFF3BBFA3),
                label: 'Savings',
                value: '₱${savings.toStringAsFixed(2)}',
                onAction: onAddToSavings != null ? () => _showAddSavingsDialog(context) : null,
              ),
              const SizedBox(width: 8),
              _CompactStat(
                icon: Icons.account_balance_wallet_rounded,
                iconColor: const Color(0xFF9B88E8),
                label: 'Monthly Budget',
                value: '₱${monthlyBudget.toStringAsFixed(2)}',
                showProgress: true,
                progressValue: budgetUsed,
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Compact stat chip
// ─────────────────────────────────────────────────────────────
class _CompactStat extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final bool showProgress;
  final double progressValue;
  final VoidCallback? onAction;

  const _CompactStat({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.showProgress = false,
    this.progressValue = 0,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final Color barColor = progressValue >= 1.0
        ? const Color(0xFFE87070)
        : progressValue >= 0.8
            ? const Color(0xFFF5A623)
            : const Color(0xFF9B88E8);

    return Expanded(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.bg.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.bg.withOpacity(0.15)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(icon, size: 11, color: iconColor),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(label,
                      style: TextStyle(color: AppColors.bg.withOpacity(0.55), fontSize: 9.5, fontWeight: FontWeight.w500, letterSpacing: 0.1),
                      overflow: TextOverflow.ellipsis, maxLines: 1),
                ),
                if (onAction != null)
                  GestureDetector(onTap: onAction, child: Icon(Icons.add_circle_rounded, size: 14, color: iconColor)),
              ],
            ),
            const SizedBox(height: 6),
            Text(value,
                style: TextStyle(color: AppColors.bg, fontSize: 13, fontWeight: FontWeight.w700, height: 1.1),
                overflow: TextOverflow.ellipsis, maxLines: 1),
            const SizedBox(height: 6),
            SizedBox(
              height: 4,
              child: showProgress
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: progressValue.clamp(0.0, 1.0),
                        minHeight: 4,
                        backgroundColor: AppColors.bg.withOpacity(0.15),
                        valueColor: AlwaysStoppedAnimation<Color>(barColor),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Sheet section header
// ─────────────────────────────────────────────────────────────
class _SheetSectionHeader extends StatelessWidget {
  final String title;
  final String? sortLabel;
  final VoidCallback? onSort;
  final Widget? action;

  const _SheetSectionHeader({required this.title, this.sortLabel, this.onSort, this.action});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: TextStyle(color: AppColors.bg, fontSize: 17, fontWeight: FontWeight.bold)),
          if (action != null)
            action!
          else
            GestureDetector(
              onTap: onSort,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: onSort != null ? 1.0 : 0.35,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.icon.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.icon.withOpacity(0.18)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.sort_rounded, size: 12, color: AppColors.icon),
                      const SizedBox(width: 4),
                      Text(sortLabel ?? 'Sort',
                          style: TextStyle(color: AppColors.icon, fontSize: 11, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 3),
                      Icon(Icons.keyboard_arrow_down_rounded, size: 12, color: AppColors.icon),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Sort sheet
// ─────────────────────────────────────────────────────────────
class _WalletSortSheet extends StatelessWidget {
  final _WalletSortBy currentSort;
  final ValueChanged<_WalletSortBy> onSortChanged;

  const _WalletSortSheet({required this.currentSort, required this.onSortChanged});

  static const _sorts = [
    (_WalletSortBy.dueDate,  Icons.schedule_rounded,    'Due Date',  'Earliest first'),
    (_WalletSortBy.amount,   Icons.attach_money_rounded, 'Amount',    'Highest first'),
    (_WalletSortBy.status,   Icons.timelapse_rounded,    'Status',    'Overdue → Paid'),
    (_WalletSortBy.category, Icons.label_rounded,        'Category',  'A → Z'),
  ];

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.of(context).size.height * 0.70;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 28),
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: BoxDecoration(
        color: AppColors.bgDeep,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.4), blurRadius: 40, offset: const Offset(0, -4))],
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 36, height: 4, margin: const EdgeInsets.only(top: 14, bottom: 18),
                decoration: BoxDecoration(color: Colors.white.withOpacity(0.18), borderRadius: BorderRadius.circular(2))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Row(children: [
                Container(
                  width: 42, height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3BBFA3).withOpacity(0.14),
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFF3BBFA3).withOpacity(0.3), width: 1.5),
                  ),
                  child: const Icon(Icons.tune_rounded, color: Color(0xFF3BBFA3), size: 21),
                ),
                const SizedBox(width: 13),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Sort Expenses', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                  Text('Choose how to order the list', style: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 12)),
                ]),
              ]),
            ),
            const SizedBox(height: 16),
            Divider(color: Colors.white.withOpacity(0.07), thickness: 1, indent: 22, endIndent: 22),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 2, 22, 10),
              child: Align(alignment: Alignment.centerLeft,
                child: Text('SORT BY', style: TextStyle(color: Colors.white.withOpacity(0.28), fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2))),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 22),
              child: Column(
                children: _sorts.map((s) {
                  final selected = s.$1 == currentSort;
                  const c = Color(0xFF3BBFA3);
                  return _WalletSortRow(
                    icon: s.$2, iconColor: selected ? c : Colors.white.withOpacity(0.4),
                    label: s.$3, subtitle: s.$4, selected: selected, accentColor: c,
                    onTap: () => onSortChanged(s.$1),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WalletSortRow extends StatefulWidget {
  final IconData icon; final Color iconColor; final String label; final String subtitle;
  final bool selected; final Color accentColor; final VoidCallback? onTap;
  const _WalletSortRow({required this.icon, required this.iconColor, required this.label,
      required this.subtitle, required this.selected, required this.accentColor, this.onTap});
  @override State<_WalletSortRow> createState() => _WalletSortRowState();
}

class _WalletSortRowState extends State<_WalletSortRow> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) {
    final c = widget.accentColor;
    final active = widget.selected || _pressed;
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) { setState(() => _pressed = false); widget.onTap?.call(); },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: active ? c.withOpacity(0.10) : Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: active ? c.withOpacity(0.45) : Colors.white.withOpacity(0.07), width: 1.2),
        ),
        child: Row(children: [
          Container(width: 38, height: 38,
            decoration: BoxDecoration(color: widget.iconColor.withOpacity(active ? 0.18 : 0.10), borderRadius: BorderRadius.circular(10)),
            child: Icon(widget.icon, color: widget.iconColor, size: 18)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.label, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(widget.subtitle, style: TextStyle(color: Colors.white.withOpacity(0.35), fontSize: 11)),
          ])),
          if (widget.selected)
            Container(width: 22, height: 22, decoration: BoxDecoration(color: c, shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, color: Colors.white, size: 14))
          else
            Icon(Icons.chevron_right_rounded, color: Colors.white.withOpacity(0.18), size: 18),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Empty state (inside sheet)
// ─────────────────────────────────────────────────────────────
class _SheetEmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  const _SheetEmptyState({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 20),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 36, color: AppColors.bg.withOpacity(0.1)),
            const SizedBox(height: 8),
            Text(message, style: TextStyle(color: AppColors.bg.withOpacity(0.3), fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Expense item row
// ─────────────────────────────────────────────────────────────
class _ExpenseItem extends StatefulWidget {
  final WalletExpense expense;
  final VoidCallback? onTogglePaid;
  final VoidCallback? onDelete;

  const _ExpenseItem({required this.expense, this.onTogglePaid, this.onDelete});

  @override State<_ExpenseItem> createState() => _ExpenseItemState();
}

class _ExpenseItemState extends State<_ExpenseItem> {
  bool _pressed = false;

  Color get _badgeColor {
    switch (widget.expense.status) {
      case WalletExpenseStatus.overdue: return const Color(0xFFE87070);
      case WalletExpenseStatus.unpaid:  return AppColors.link;
      case WalletExpenseStatus.paid:    return const Color(0xFF3BBFA3);
    }
  }

  String get _badgeLabel {
    switch (widget.expense.status) {
      case WalletExpenseStatus.overdue: return 'Overdue ⚠';
      case WalletExpenseStatus.unpaid:  return 'Unpaid';
      case WalletExpenseStatus.paid:    return 'Paid';
    }
  }

  void _openDetail(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _ExpenseDetailSheet(
        expense: widget.expense,
        onTogglePaid: widget.onTogglePaid,
        onDelete: widget.onDelete,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.expense;
    final deductUi = expenseUsesBudgetBucket(e) ? budgetDeductUiForExpense(e) : null;
    return GestureDetector(
      onTap: () => _openDetail(context),
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        color: _pressed ? AppColors.icon.withOpacity(0.04) : Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34, height: 34,
                decoration: BoxDecoration(color: e.iconColor.withOpacity(0.12), shape: BoxShape.circle),
                child: Icon(e.icon, color: e.iconColor, size: 17),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(e.name,
                              style: TextStyle(color: AppColors.bg, fontSize: 14, fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: _badgeColor.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: _badgeColor.withOpacity(0.3)),
                          ),
                          child: Text(_badgeLabel, style: TextStyle(color: _badgeColor, fontSize: 10, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Text('₱${e.amount.toStringAsFixed(2)}',
                            style: TextStyle(color: AppColors.bg, fontSize: 13, fontWeight: FontWeight.w600)),
                        if (e.bigBudgetCategory != null && e.bigBudgetCategory!.trim().isNotEmpty) ...[
                          Text(' – ', style: TextStyle(color: AppColors.icon, fontSize: 12)),
                          Expanded(
                            child: Text(
                              e.bigBudgetCategory!.trim(),
                              style: TextStyle(color: AppColors.icon, fontSize: 11),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ] else if (e.savingNote != null) ...[
                          Text(' – ', style: TextStyle(color: AppColors.icon, fontSize: 12)),
                          Expanded(
                            child: Text(
                              e.savingNote!,
                              style: TextStyle(color: AppColors.icon, fontSize: 11),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(Icons.access_time_rounded, size: 11, color: AppColors.icon),
                        const SizedBox(width: 3),
                        Text(e.dateRange, style: TextStyle(color: AppColors.icon, fontSize: 11)),
                        if (deductUi != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: deductUi.color.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(deductUi.icon, size: 8, color: deductUi.color),
                                const SizedBox(width: 3),
                                Text(deductUi.label,
                                    style: TextStyle(color: deductUi.color, fontSize: 9, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    Divider(height: 16, color: AppColors.lightFill),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Expense detail sheet
// ─────────────────────────────────────────────────────────────
class _ExpenseDetailSheet extends StatefulWidget {
  final WalletExpense expense;
  final VoidCallback? onTogglePaid;
  final VoidCallback? onDelete;

  const _ExpenseDetailSheet({required this.expense, this.onTogglePaid, this.onDelete});

  @override State<_ExpenseDetailSheet> createState() => _ExpenseDetailSheetState();
}

class _ExpenseDetailSheetState extends State<_ExpenseDetailSheet> {
  late WalletExpenseStatus _status;

  @override
  void initState() {
    super.initState();
    _status = widget.expense.status;
  }

  Color get _catColor {
    final t = widget.expense.bigBudgetCategory?.trim();
    if (t != null && t.isNotEmpty) return const Color(0xFFF5A623);
    return widget.expense.category.color;
  }
  Color get _statusColor {
    switch (_status) {
      case WalletExpenseStatus.overdue: return const Color(0xFFE87070);
      case WalletExpenseStatus.unpaid:  return AppColors.link;
      case WalletExpenseStatus.paid:    return const Color(0xFF3BBFA3);
    }
  }
  IconData get _statusIcon {
    switch (_status) {
      case WalletExpenseStatus.overdue: return Icons.warning_amber_rounded;
      case WalletExpenseStatus.unpaid:  return Icons.radio_button_unchecked_rounded;
      case WalletExpenseStatus.paid:    return Icons.check_circle_rounded;
    }
  }
  String get _statusLabel {
    switch (_status) {
      case WalletExpenseStatus.overdue: return 'Overdue';
      case WalletExpenseStatus.unpaid:  return 'Unpaid';
      case WalletExpenseStatus.paid:    return 'Paid';
    }
  }

  void _openStatusPicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _PaymentStatusPickerSheet(
        current: _status,
        onSelected: (s) {
          Navigator.pop(context);
          if (s != _status) {
            widget.onTogglePaid?.call();
            setState(() => _status = s);
          }
        },
      ),
    );
  }

  void _confirmDelete(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (confirmCtx) => Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 28),
        decoration: BoxDecoration(
          color: AppColors.bgDeep,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.4), blurRadius: 40, offset: const Offset(0, -4))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 36, height: 4, margin: const EdgeInsets.only(top: 14, bottom: 20),
                decoration: BoxDecoration(color: Colors.white.withOpacity(0.18), borderRadius: BorderRadius.circular(2))),
            Container(
              width: 52, height: 52,
              decoration: BoxDecoration(
                color: const Color(0xFFE87070).withOpacity(0.12), shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFE87070).withOpacity(0.3), width: 1.5),
              ),
              child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFE87070), size: 26),
            ),
            const SizedBox(height: 14),
            const Text('Remove Expense?', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text('This cannot be undone', style: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 13)),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Row(children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.pop(confirmCtx),
                    child: Container(height: 46,
                      decoration: BoxDecoration(color: Colors.white.withOpacity(0.07), borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white.withOpacity(0.1))),
                      child: const Center(child: Text('Cancel', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)))),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GestureDetector(
                    onTap: () { widget.onDelete?.call(); Navigator.pop(confirmCtx); Navigator.pop(context); },
                    child: Container(height: 46,
                      decoration: BoxDecoration(color: const Color(0xFFE87070).withOpacity(0.15), borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE87070).withOpacity(0.4))),
                      child: const Center(child: Text('Delete', style: TextStyle(color: Color(0xFFE87070), fontWeight: FontWeight.bold)))),
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.expense;
    final bottomPad = MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).padding.bottom;
    return ListenableBuilder(
      listenable: WalletStore.instance,
      builder: (context, _) {
        final deductUi = expenseUsesBudgetBucket(e) ? budgetDeductUiForExpense(e) : null;

    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      decoration: BoxDecoration(
        color: AppColors.bgDeep,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: _catColor.withOpacity(0.25), width: 1),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.45), blurRadius: 32, offset: const Offset(0, -8)),
          BoxShadow(color: _catColor.withOpacity(0.08), blurRadius: 40, spreadRadius: -4),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Center(child: Container(width: 38, height: 4, decoration: BoxDecoration(color: Colors.white.withOpacity(0.18), borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 18),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.72),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(22, 0, 22, 24 + bottomPad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                        decoration: BoxDecoration(color: _catColor.withOpacity(0.18), borderRadius: BorderRadius.circular(20), border: Border.all(color: _catColor.withOpacity(0.4), width: 1)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(
                            (e.bigBudgetCategory != null && e.bigBudgetCategory!.trim().isNotEmpty)
                                ? Icons.bolt_rounded
                                : e.category.icon,
                            size: 11,
                            color: _catColor,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            (e.bigBudgetCategory != null && e.bigBudgetCategory!.trim().isNotEmpty)
                                ? e.bigBudgetCategory!.trim()
                                : e.category.uiListLabel,
                            style: TextStyle(color: _catColor, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.2),
                          ),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      // Deduct-from badge
                      if (deductUi != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                          decoration: BoxDecoration(color: deductUi.color.withOpacity(0.12), borderRadius: BorderRadius.circular(20), border: Border.all(color: deductUi.color.withOpacity(0.3))),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(deductUi.icon, size: 11, color: deductUi.color),
                            const SizedBox(width: 5),
                            Text('from ${deductUi.label}', style: TextStyle(color: deductUi.color, fontSize: 10.5, fontWeight: FontWeight.w600)),
                          ]),
                        ),
                      const Spacer(),
                      if (widget.onDelete != null)
                        GestureDetector(
                          onTap: () => _confirmDelete(context),
                          child: Container(width: 32, height: 32,
                            decoration: BoxDecoration(color: const Color(0xFFE05C5C).withOpacity(0.12), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE05C5C).withOpacity(0.25))),
                            child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFE05C5C), size: 16)),
                        ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(width: 30, height: 30,
                          decoration: BoxDecoration(color: Colors.white.withOpacity(0.08), shape: BoxShape.circle, border: Border.all(color: Colors.white.withOpacity(0.1))),
                          child: Icon(Icons.close_rounded, size: 16, color: Colors.white.withOpacity(0.55))),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(e.name, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, height: 1.2)),
                  if (e.savingNote != null) ...[
                    const SizedBox(height: 6),
                    Row(children: [
                      Icon(Icons.notes_rounded, size: 13, color: Colors.white.withOpacity(0.4)),
                      const SizedBox(width: 5),
                      Text(e.savingNote!, style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 12.5, fontWeight: FontWeight.w500)),
                    ]),
                  ],
                  const SizedBox(height: 20),
                  if (widget.onTogglePaid != null)
                    GestureDetector(
                      onTap: () => _openStatusPicker(context),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        decoration: BoxDecoration(
                          color: _statusColor.withOpacity(0.1), borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _statusColor.withOpacity(0.35), width: 1),
                        ),
                        child: Row(
                          children: [
                            Icon(_statusIcon, color: _statusColor, size: 18),
                            const SizedBox(width: 10),
                            Text(_statusLabel, style: TextStyle(color: _statusColor, fontSize: 13.5, fontWeight: FontWeight.w700)),
                            const Spacer(),
                            Text(_status == WalletExpenseStatus.overdue ? 'Mark as paid' : 'Tap to change',
                                style: TextStyle(color: _statusColor.withOpacity(0.5), fontSize: 10.5)),
                            const SizedBox(width: 4),
                            Icon(Icons.chevron_right_rounded, color: _statusColor.withOpacity(0.5), size: 14),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  _ExpenseInfoGrid(children: [
                    _ExpenseInfoTile(icon: Icons.attach_money_rounded, label: 'Amount', value: '₱${e.amount.toStringAsFixed(2)}', color: _catColor),
                    _ExpenseInfoTile(
                      icon: Icons.category_rounded,
                      label: (e.bigBudgetCategory != null && e.bigBudgetCategory!.trim().isNotEmpty)
                          ? 'Event type'
                          : 'Category',
                      value: (e.bigBudgetCategory != null && e.bigBudgetCategory!.trim().isNotEmpty)
                          ? e.bigBudgetCategory!.trim()
                          : e.category.uiListLabel,
                      color: _catColor,
                    ),
                    _ExpenseInfoTile(icon: Icons.access_time_rounded, label: 'Date', value: e.dateRange, color: AppColors.icon),
                    if (deductUi != null)
                      _ExpenseInfoTile(icon: deductUi.icon, label: 'Deducted From', value: deductUi.label, color: deductUi.color)
                    else
                      _ExpenseInfoTile(icon: Icons.money_off_rounded, label: 'Deducted From', value: '—', color: AppColors.subtitle),
                    if (e.paidAt != null)
                      _ExpenseInfoTile(icon: Icons.check_circle_outline_rounded, label: 'Paid On',
                          value: '${e.paidAt!.day}/${e.paidAt!.month}/${e.paidAt!.year}', color: const Color(0xFF3BBFA3)),
                  ]),
                ],
              ),
            ),
          ),
        ],
      ),
    );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Payment status picker
// ─────────────────────────────────────────────────────────────
class _PaymentStatusPickerSheet extends StatelessWidget {
  final WalletExpenseStatus current;
  final ValueChanged<WalletExpenseStatus> onSelected;

  const _PaymentStatusPickerSheet({required this.current, required this.onSelected});

  static const _label = {
    WalletExpenseStatus.unpaid:  'Unpaid',
    WalletExpenseStatus.paid:    'Paid',
    WalletExpenseStatus.overdue: 'Overdue',
  };
  static final _color = {
    WalletExpenseStatus.unpaid:  AppColors.link,
    WalletExpenseStatus.paid:    Color(0xFF3BBFA3),
    WalletExpenseStatus.overdue: Color(0xFFE87070),
  };
  static const _icon = {
    WalletExpenseStatus.unpaid:  Icons.radio_button_unchecked_rounded,
    WalletExpenseStatus.paid:    Icons.check_circle_rounded,
    WalletExpenseStatus.overdue: Icons.warning_amber_rounded,
  };
  static const _desc = {
    WalletExpenseStatus.unpaid:  'Payment is pending',
    WalletExpenseStatus.paid:    'Payment has been made',
    WalletExpenseStatus.overdue: 'Payment is past due date',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 28),
      decoration: BoxDecoration(
        color: AppColors.bgDeep, borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.4), blurRadius: 40, offset: const Offset(0, -4))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 36, height: 4, margin: const EdgeInsets.only(top: 14, bottom: 18),
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.18), borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Row(children: [
              Container(width: 42, height: 42,
                decoration: BoxDecoration(color: const Color(0xFF3BBFA3).withOpacity(0.14), shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFF3BBFA3).withOpacity(0.3), width: 1.5)),
                child: const Icon(Icons.swap_horiz_rounded, color: Color(0xFF3BBFA3), size: 22)),
              const SizedBox(width: 13),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Update Payment Status', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                Text('Mark as paid once you\'ve settled it', style: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 12)),
              ]),
            ]),
          ),
          const SizedBox(height: 16),
          Divider(color: Colors.white.withOpacity(0.07), thickness: 1, indent: 22, endIndent: 22),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 22),
            child: Column(
              children: [WalletExpenseStatus.unpaid, WalletExpenseStatus.paid].map((s) {
                final isCurrent = s == current;
                final c = _color[s]!;
                return _PaymentStatusCard(
                  icon: _icon[s]!, iconColor: c, label: _label[s]!,
                  description: _desc[s]!, selected: isCurrent, onTap: () => onSelected(s),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentStatusCard extends StatefulWidget {
  final IconData icon; final Color iconColor; final String label;
  final String description; final bool selected; final VoidCallback onTap;
  const _PaymentStatusCard({required this.icon, required this.iconColor, required this.label,
      required this.description, required this.selected, required this.onTap});
  @override State<_PaymentStatusCard> createState() => _PaymentStatusCardState();
}

class _PaymentStatusCardState extends State<_PaymentStatusCard> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) {
    final c = widget.iconColor;
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) { setState(() => _pressed = false); widget.onTap(); },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 130),
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: (_pressed || widget.selected) ? c.withOpacity(0.12) : Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: (_pressed || widget.selected) ? c.withOpacity(0.55) : Colors.white.withOpacity(0.08), width: 1.3),
        ),
        child: Row(children: [
          Container(width: 46, height: 46,
            decoration: BoxDecoration(color: c.withOpacity(0.13), borderRadius: BorderRadius.circular(13), border: Border.all(color: c.withOpacity(0.25), width: 1.2)),
            child: Icon(widget.icon, color: c, size: 22)),
          const SizedBox(width: 13),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.label, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 3),
            Text(widget.description, style: TextStyle(color: Colors.white.withOpacity(0.37), fontSize: 12)),
          ])),
          const SizedBox(width: 6),
          if (widget.selected)
            Container(width: 22, height: 22, decoration: BoxDecoration(color: c, shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, color: Colors.white, size: 14))
          else
            Icon(Icons.chevron_right_rounded, color: Colors.white.withOpacity(0.2), size: 20),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Info grid helpers
// ─────────────────────────────────────────────────────────────
class _ExpenseInfoGrid extends StatelessWidget {
  final List<Widget> children;
  const _ExpenseInfoGrid({required this.children});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (int i = 0; i < children.length; i += 2) {
      rows.add(Row(children: [
        Expanded(child: children[i]),
        const SizedBox(width: 10),
        Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox.shrink()),
      ]));
      if (i + 2 < children.length) rows.add(const SizedBox(height: 10));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }
}

class _ExpenseInfoTile extends StatelessWidget {
  final IconData icon; final String label; final String value; final Color color;
  const _ExpenseInfoTile({required this.icon, required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.08), width: 0.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 5),
          Text(label.toUpperCase(), style: TextStyle(color: color.withOpacity(0.65), fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
        ]),
        const SizedBox(height: 5),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.3)),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Savings log item
// ─────────────────────────────────────────────────────────────
class _SavingsLogItem extends StatelessWidget {
  final SavingsEntry entry;
  const _SavingsLogItem({required this.entry});

  @override
  Widget build(BuildContext context) {
    final dateStr = '${entry.date.day}/${entry.date.month}/${entry.date.year}';
    final isWithdrawal = entry.amount < 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Row(
        children: [
          Container(
            width: 34, height: 34,
            decoration: BoxDecoration(
              color: isWithdrawal ? const Color(0xFF9B88E8).withOpacity(0.12) : const Color(0xFF3BBFA3).withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(isWithdrawal ? Icons.arrow_circle_down_rounded : Icons.savings_rounded,
                color: isWithdrawal ? const Color(0xFF9B88E8) : const Color(0xFF3BBFA3), size: 17),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(entry.note ?? (isWithdrawal ? 'Withdrawal' : 'Savings'),
                        style: TextStyle(color: AppColors.bg, fontSize: 14, fontWeight: FontWeight.bold)),
                    Text(
                      '${isWithdrawal ? "–" : "+"}₱${entry.amount.abs().toStringAsFixed(2)}',
                      style: TextStyle(
                        color: isWithdrawal ? const Color(0xFF9B88E8) : const Color(0xFF3BBFA3),
                        fontSize: 13, fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(children: [
                  Icon(Icons.access_time_rounded, size: 11, color: AppColors.icon),
                  const SizedBox(width: 3),
                  Text(dateStr, style: TextStyle(color: AppColors.icon, fontSize: 11)),
                ]),
                Divider(height: 16, color: AppColors.lightFill),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// IndexedExpense wrapper
// ─────────────────────────────────────────────────────────────
extension WalletExpenseIndexed on WalletExpense {
  int? get _storeIndex => null;
}

class IndexedExpense extends WalletExpense {
  final int storeIndex;

  IndexedExpense({required WalletExpense expense, required this.storeIndex})
      : super(
          id:        expense.id,
          name:      expense.name,
          amount:    expense.amount,
          dateRange: expense.dateRange,
          dueDate:   expense.dueDate,
          paidAt:    expense.paidAt,
          status:    expense.status,
          icon:      expense.icon,
          iconColor: expense.iconColor,
          savingNote: expense.savingNote,
          category:  expense.category,
          taskId:    expense.taskId,
          eventId:   expense.eventId,
          deductFrom: expense.deductFrom,
          customBudgetKey: expense.customBudgetKey,
        );

  @override
  int? get _storeIndex => storeIndex;
}

// ─────────────────────────────────────────────────────────────
// Add Savings sheet
// ─────────────────────────────────────────────────────────────
class _AddSavingsSheet extends StatefulWidget {
  final void Function(double amount, String? note) onAdd;
  const _AddSavingsSheet({required this.onAdd});
  @override State<_AddSavingsSheet> createState() => _AddSavingsSheetState();
}

class _AddSavingsSheetState extends State<_AddSavingsSheet> {
  final _amountController = TextEditingController();
  final _noteController   = TextEditingController();
  String? _amountError;

  @override void dispose() { _amountController.dispose(); _noteController.dispose(); super.dispose(); }

  void _submit() {
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) { setState(() => _amountError = 'Enter a valid amount'); return; }
    final note = _noteController.text.trim().isEmpty ? null : _noteController.text.trim();
    Navigator.pop(context);
    widget.onAdd(amount, note);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: Container(
        margin: EdgeInsets.fromLTRB(12, 0, 12, 24 + mq.padding.bottom),
        decoration: BoxDecoration(
          color: AppColors.bgDeep, borderRadius: BorderRadius.circular(26),
          border: Border.all(color: AppColors.text.withOpacity(0.08)),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.45), blurRadius: 40, offset: const Offset(0, -4))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 36, height: 4, margin: const EdgeInsets.only(top: 12),
                decoration: BoxDecoration(color: AppColors.text.withOpacity(0.18), borderRadius: BorderRadius.circular(2))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
              child: Row(children: [
                Container(width: 42, height: 42,
                  decoration: BoxDecoration(color: const Color(0xFF3BBFA3).withOpacity(0.14), shape: BoxShape.circle, border: Border.all(color: const Color(0xFF3BBFA3).withOpacity(0.3), width: 1.5)),
                  child: const Icon(Icons.savings_rounded, color: Color(0xFF3BBFA3), size: 21)),
                const SizedBox(width: 13),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Add to Savings', style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.bold)),
                  Text('Set aside money for later', style: TextStyle(color: AppColors.text.withOpacity(0.4), fontSize: 12)),
                ]),
                const Spacer(),
                GestureDetector(onTap: () => Navigator.pop(context),
                  child: Container(width: 32, height: 32, decoration: BoxDecoration(color: AppColors.text.withOpacity(0.07), shape: BoxShape.circle),
                    child: Icon(Icons.close_rounded, color: AppColors.text.withOpacity(0.5), size: 17))),
              ]),
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: AppColors.text.withOpacity(0.07)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.attach_money_rounded, color: AppColors.subtitle, size: 12),
                  const SizedBox(width: 5),
                  Text('Amount', style: TextStyle(color: AppColors.subtitle, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                ]),
                const SizedBox(height: 8),
                TextField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600),
                  onChanged: (_) { if (_amountError != null) setState(() => _amountError = null); },
                  decoration: InputDecoration(
                    hintText: 'e.g. 250.00',
                    hintStyle: TextStyle(color: AppColors.text.withOpacity(0.22), fontSize: 15, fontWeight: FontWeight.w500),
                    prefixIcon: Padding(padding: const EdgeInsets.only(left: 14, right: 8),
                      child: Text('₱', style: TextStyle(color: const Color(0xFF3BBFA3), fontSize: 16, fontWeight: FontWeight.bold))),
                    prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                    errorText: _amountError, errorStyle: const TextStyle(color: Color(0xFFE87070), fontSize: 11),
                    filled: true, fillColor: AppColors.text.withOpacity(0.05),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFF3BBFA3), width: 1.5)),
                    errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFFE87070))),
                    focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFFE87070))),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  ),
                ),
                const SizedBox(height: 16),
                Row(children: [
                  Icon(Icons.notes_rounded, color: AppColors.subtitle, size: 12),
                  const SizedBox(width: 5),
                  Text('Note', style: TextStyle(color: AppColors.subtitle, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                  const SizedBox(width: 6),
                  Text('optional', style: TextStyle(color: AppColors.text.withOpacity(0.25), fontSize: 10, fontStyle: FontStyle.italic)),
                ]),
                const SizedBox(height: 8),
                TextField(
                  controller: _noteController,
                  style: TextStyle(color: AppColors.text, fontSize: 14),
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'e.g. Weekly allowance savings',
                    hintStyle: TextStyle(color: AppColors.text.withOpacity(0.22), fontSize: 14),
                    filled: true, fillColor: AppColors.text.withOpacity(0.05),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFF3BBFA3), width: 1.5)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  ),
                ),
              ]),
            ),
            Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.text.withOpacity(0.07)))),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
              child: SizedBox(
                width: double.infinity, height: 50,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: const LinearGradient(colors: [Color(0xFF3BBFA3), Color(0xFF2FA898)]),
                    boxShadow: [BoxShadow(color: const Color(0xFF3BBFA3).withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 4))],
                  ),
                  child: Material(color: Colors.transparent, child: InkWell(
                    borderRadius: BorderRadius.circular(14), onTap: _submit,
                    child: Center(child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.savings_rounded, color: AppColors.bg, size: 18),
                      const SizedBox(width: 7),
                      Text('Add to Savings', style: TextStyle(color: AppColors.bg, fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 0.3)),
                    ])),
                  )),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Withdraw sheet
// ─────────────────────────────────────────────────────────────
class _WithdrawSheet extends StatefulWidget {
  final double savings;
  final void Function(double amount, String? note) onWithdraw;
  const _WithdrawSheet({required this.savings, required this.onWithdraw});
  @override State<_WithdrawSheet> createState() => _WithdrawSheetState();
}

class _WithdrawSheetState extends State<_WithdrawSheet> {
  final _amountController = TextEditingController();
  final _noteController   = TextEditingController();
  String? _amountError;

  @override void dispose() { _amountController.dispose(); _noteController.dispose(); super.dispose(); }

  void _submit() {
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) { setState(() => _amountError = 'Enter a valid amount'); return; }
    if (amount > widget.savings) { setState(() => _amountError = 'Exceeds your savings (₱${widget.savings.toStringAsFixed(2)})'); return; }
    final note = _noteController.text.trim().isEmpty ? null : _noteController.text.trim();
    Navigator.pop(context);
    widget.onWithdraw(amount, note);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: Container(
        margin: EdgeInsets.fromLTRB(12, 0, 12, 24 + mq.padding.bottom),
        decoration: BoxDecoration(
          color: AppColors.bgDeep, borderRadius: BorderRadius.circular(26),
          border: Border.all(color: AppColors.text.withOpacity(0.08)),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.45), blurRadius: 40, offset: const Offset(0, -4))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 36, height: 4, margin: const EdgeInsets.only(top: 12),
                decoration: BoxDecoration(color: AppColors.text.withOpacity(0.18), borderRadius: BorderRadius.circular(2))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
              child: Row(children: [
                Container(width: 42, height: 42,
                  decoration: BoxDecoration(color: const Color(0xFF9B88E8).withOpacity(0.14), shape: BoxShape.circle, border: Border.all(color: const Color(0xFF9B88E8).withOpacity(0.3), width: 1.5)),
                  child: const Icon(Icons.arrow_circle_down_rounded, color: Color(0xFF9B88E8), size: 21)),
                const SizedBox(width: 13),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Withdraw Savings', style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.bold)),
                  Text('Available: ₱${widget.savings.toStringAsFixed(2)}', style: TextStyle(color: AppColors.text.withOpacity(0.4), fontSize: 12)),
                ]),
                const Spacer(),
                GestureDetector(onTap: () => Navigator.pop(context),
                  child: Container(width: 32, height: 32, decoration: BoxDecoration(color: AppColors.text.withOpacity(0.07), shape: BoxShape.circle),
                    child: Icon(Icons.close_rounded, color: AppColors.text.withOpacity(0.5), size: 17))),
              ]),
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: AppColors.text.withOpacity(0.07)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.attach_money_rounded, color: AppColors.subtitle, size: 12),
                  const SizedBox(width: 5),
                  Text('Amount', style: TextStyle(color: AppColors.subtitle, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                ]),
                const SizedBox(height: 8),
                TextField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600),
                  onChanged: (_) { if (_amountError != null) setState(() => _amountError = null); },
                  decoration: InputDecoration(
                    hintText: 'e.g. 100.00',
                    hintStyle: TextStyle(color: AppColors.text.withOpacity(0.22), fontSize: 15, fontWeight: FontWeight.w500),
                    prefixIcon: Padding(padding: const EdgeInsets.only(left: 14, right: 8),
                      child: Text('₱', style: TextStyle(color: const Color(0xFF9B88E8), fontSize: 16, fontWeight: FontWeight.bold))),
                    prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                    errorText: _amountError, errorStyle: const TextStyle(color: Color(0xFFE87070), fontSize: 11),
                    filled: true, fillColor: AppColors.text.withOpacity(0.05),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFF9B88E8), width: 1.5)),
                    errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFFE87070))),
                    focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFFE87070))),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  ),
                ),
                const SizedBox(height: 16),
                Row(children: [
                  Icon(Icons.notes_rounded, color: AppColors.subtitle, size: 12),
                  const SizedBox(width: 5),
                  Text('Note', style: TextStyle(color: AppColors.subtitle, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                  const SizedBox(width: 6),
                  Text('optional', style: TextStyle(color: AppColors.text.withOpacity(0.25), fontSize: 10, fontStyle: FontStyle.italic)),
                ]),
                const SizedBox(height: 8),
                TextField(
                  controller: _noteController,
                  style: TextStyle(color: AppColors.text, fontSize: 14),
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'e.g. Grocery run',
                    hintStyle: TextStyle(color: AppColors.text.withOpacity(0.22), fontSize: 14),
                    filled: true, fillColor: AppColors.text.withOpacity(0.05),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFF9B88E8), width: 1.5)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  ),
                ),
              ]),
            ),
            Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.text.withOpacity(0.07)))),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
              child: SizedBox(
                width: double.infinity, height: 50,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: const LinearGradient(colors: [Color(0xFF9B88E8), Color(0xFF7B6BC8)]),
                    boxShadow: [BoxShadow(color: const Color(0xFF9B88E8).withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 4))],
                  ),
                  child: Material(color: Colors.transparent, child: InkWell(
                    borderRadius: BorderRadius.circular(14), onTap: _submit,
                    child: Center(child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.arrow_circle_down_rounded, color: AppColors.text, size: 18),
                      const SizedBox(width: 7),
                      Text('Withdraw', style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 0.3)),
                    ])),
                  )),
                ),
              ),
            ),
          ],
        ),
      ),
 );
  }
}

void showCreateWalletEntrySheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _LogTransactionPickerSheet(
      onAdd: (expense) => WalletStore.instance.addExpense(expense),
    ),
  );
}

class _LogTransactionPickerSheet extends StatelessWidget {
  final void Function(WalletExpense expense) onAdd;
  const _LogTransactionPickerSheet({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 28),
      decoration: BoxDecoration(
        color: AppColors.bgDeep,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.45), blurRadius: 40, offset: const Offset(0, -4))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36, height: 4,
            margin: const EdgeInsets.only(top: 12, bottom: 20),
            decoration: BoxDecoration(color: Colors.white.withOpacity(0.18), borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Log Transaction', style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('What kind of transaction is this?', style: TextStyle(color: AppColors.text.withOpacity(0.4), fontSize: 13)),
                const SizedBox(height: 20),
                _LogTypeOption(
                  icon: Icons.receipt_long_rounded,
                  iconColor: AppColors.accent,
                  title: 'Expense',
                  subtitle: 'Regular purchase or bill',
                  onTap: () {
                    Navigator.pop(context);
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => _AddExpenseSheet(onAdd: onAdd),
                    );
                  },
                ),
                const SizedBox(height: 10),
                _LogTypeOption(
                  icon: Icons.bolt_rounded,
                  iconColor: const Color(0xFFF5A623),
                  title: 'Big Budget Event',
                  subtitle: 'Large or multi-category expense',
                  onTap: () {
                    Navigator.pop(context);
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => _BigBudgetEventSheet(onAdd: onAdd),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LogTypeOption extends StatefulWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _LogTypeOption({required this.icon, required this.iconColor, required this.title, required this.subtitle, required this.onTap});
  @override State<_LogTypeOption> createState() => _LogTypeOptionState();
}

class _LogTypeOptionState extends State<_LogTypeOption> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) {
    final c = widget.iconColor;
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) { setState(() => _pressed = false); widget.onTap(); },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: _pressed ? c.withOpacity(0.10) : Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _pressed ? c.withOpacity(0.5) : Colors.white.withOpacity(0.08), width: 1.2),
        ),
        child: Row(
          children: [
            Container(
              width: 38, height: 38,
              decoration: BoxDecoration(color: c.withOpacity(0.14), borderRadius: BorderRadius.circular(11)),
              child: Icon(widget.icon, color: c, size: 20),
            ),
            const SizedBox(width: 13),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.title, style: TextStyle(color: AppColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(widget.subtitle, style: TextStyle(color: AppColors.text.withOpacity(0.4), fontSize: 12)),
              ],
            )),
            Icon(Icons.chevron_right_rounded, color: AppColors.text.withOpacity(0.2), size: 18),
          ],
        ),
      ),
  );
  }
}

// ─────────────────────────────────────────────────────────────
// Edit Custom Categories sheet — callable from Wallet screen
// ─────────────────────────────────────────────────────────────
void showEditCustomCategoriesSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _EditCustomCategoriesSheet(),
  );
}

class _EditCustomCategoriesSheet extends StatefulWidget {
  const _EditCustomCategoriesSheet();
  @override State<_EditCustomCategoriesSheet> createState() => _EditCustomCategoriesSheetState();
}

class _EditCustomCategoriesSheetState extends State<_EditCustomCategoriesSheet> {
  late List<Map<String, dynamic>> _cats;
  bool _dirty = false;

  static const _palette = [
    Color(0xFF9B88E8), Color(0xFF3BBFA3), Color(0xFFE87070),
    Color(0xFFE8D870), Color(0xFF4A90D9), Color(0xFFE8A870),
    Color(0xFFF5A623), Color(0xFFB8E898),
  ];
  static const _icons = [
    Icons.folder_rounded, Icons.star_rounded, Icons.favorite_rounded,
    Icons.sports_esports_rounded, Icons.book_rounded, Icons.music_note_rounded,
    Icons.directions_run_rounded, Icons.shopping_bag_rounded,
    Icons.medical_services_rounded, Icons.home_rounded,
  ];

  @override
  void initState() {
    super.initState();
    // Deep copy so edits don't mutate store until Save
    _cats = WalletStore.instance.customCategories.map((c) => {
      'key':                c['key'],
      'name':               c['name'],
      'iconCode':           c['iconCode'],
      'colorValue':         c['colorValue'],
      'dailyAmount':        c['dailyAmount'],
      // Runtime helpers
      'icon':  IconData((c['iconCode'] as num).toInt(), fontFamily: 'MaterialIcons'),
      'color': Color((c['colorValue'] as num).toInt()),
    }).toList();
  }

  Future<void> _save() async {
    final toSave = _cats.map((c) => {
      'key':                c['key'],
      'name':               c['name'],
      'iconCode':           (c['icon'] as IconData).codePoint,
      'colorValue':         (c['color'] as Color).value,
      'dailyAmount':        c['dailyAmount'],
    }).toList();
    await WalletStore.instance.setCustomCategories(toSave);
    if (mounted) Navigator.pop(context);
  }

  void _addNew() {
    setState(() {
      _dirty = true;
      _cats.add({
        'key':                'custom_${DateTime.now().millisecondsSinceEpoch}',
        'name':               '',
        'icon':               Icons.folder_rounded,
        'iconCode':           Icons.folder_rounded.codePoint,
        'color':              const Color(0xFF9B88E8),
        'colorValue':         const Color(0xFF9B88E8).value,
        'dailyAmount':        0.0,
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Container(
      margin: EdgeInsets.fromLTRB(12, 0, 12, 24 + mq.padding.bottom),
      constraints: BoxConstraints(maxHeight: mq.size.height * 0.88),
      decoration: BoxDecoration(
        color: AppColors.bgDeep,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.text.withOpacity(0.08)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.45), blurRadius: 40, offset: const Offset(0, -4))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Container(width: 36, height: 4, margin: const EdgeInsets.only(top: 12),
              decoration: BoxDecoration(color: AppColors.text.withOpacity(0.18), borderRadius: BorderRadius.circular(2))),
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
            child: Row(children: [
              Container(width: 42, height: 42,
                decoration: BoxDecoration(color: AppColors.accent.withOpacity(0.14), shape: BoxShape.circle, border: Border.all(color: AppColors.accent.withOpacity(0.3), width: 1.5)),
                child: Icon(Icons.tune_rounded, color: AppColors.accent, size: 21)),
              const SizedBox(width: 13),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Edit Categories', style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.bold)),
                Text('Manage your custom budget buckets', style: TextStyle(color: AppColors.text.withOpacity(0.4), fontSize: 12)),
              ])),
              GestureDetector(onTap: () => Navigator.pop(context),
                child: Container(width: 32, height: 32, decoration: BoxDecoration(color: AppColors.text.withOpacity(0.07), shape: BoxShape.circle),
                  child: Icon(Icons.close_rounded, color: AppColors.text.withOpacity(0.5), size: 17))),
            ]),
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: AppColors.text.withOpacity(0.07)),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('When balances start building', style: TextStyle(color: AppColors.text, fontSize: 13, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('Applies to Per Diem, Academics, Discretionary, Savings, and every custom bucket.', style: TextStyle(color: AppColors.text.withOpacity(0.42), fontSize: 11, height: 1.35)),
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () async {
                  await WalletStore.instance.setCategoryAccrualFromMonthStart(true);
                  if (mounted) setState(() {});
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: WalletStore.instance.categoryAccrualFromMonthStart ? const Color(0xFF9B88E8).withOpacity(0.12) : AppColors.bgMid,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: WalletStore.instance.categoryAccrualFromMonthStart ? const Color(0xFF9B88E8).withOpacity(0.35) : AppColors.text.withOpacity(0.08)),
                  ),
                  child: Row(children: [
                    Icon(Icons.calendar_month_rounded, size: 16, color: WalletStore.instance.categoryAccrualFromMonthStart ? const Color(0xFF9B88E8) : AppColors.text.withOpacity(0.45)),
                    const SizedBox(width: 10),
                    Expanded(child: Text('From 1st of this month', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WalletStore.instance.categoryAccrualFromMonthStart ? const Color(0xFF9B88E8) : AppColors.text))),
                    Icon(WalletStore.instance.categoryAccrualFromMonthStart ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, size: 16, color: WalletStore.instance.categoryAccrualFromMonthStart ? const Color(0xFF9B88E8) : AppColors.text.withOpacity(0.25)),
                  ]),
                ),
              ),
              const SizedBox(height: 8),
              GestureDetector(
                onTap: () async {
                  await WalletStore.instance.setCategoryAccrualFromMonthStart(false);
                  if (mounted) setState(() {});
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: !WalletStore.instance.categoryAccrualFromMonthStart ? const Color(0xFF9B88E8).withOpacity(0.12) : AppColors.bgMid,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: !WalletStore.instance.categoryAccrualFromMonthStart ? const Color(0xFF9B88E8).withOpacity(0.35) : AppColors.text.withOpacity(0.08)),
                  ),
                  child: Row(children: [
                    Icon(Icons.flag_rounded, size: 16, color: !WalletStore.instance.categoryAccrualFromMonthStart ? const Color(0xFF9B88E8) : AppColors.text.withOpacity(0.45)),
                    const SizedBox(width: 10),
                    Expanded(child: Text('From wallet setup date', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: !WalletStore.instance.categoryAccrualFromMonthStart ? const Color(0xFF9B88E8) : AppColors.text))),
                    Icon(!WalletStore.instance.categoryAccrualFromMonthStart ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, size: 16, color: !WalletStore.instance.categoryAccrualFromMonthStart ? const Color(0xFF9B88E8) : AppColors.text.withOpacity(0.25)),
                  ]),
                ),
              ),
            ]),
          ),

          // List
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(children: [
                if (_cats.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Column(children: [
                      Icon(Icons.folder_open_rounded, size: 40, color: AppColors.text.withOpacity(0.15)),
                      const SizedBox(height: 10),
                      Text('No custom categories yet', style: TextStyle(color: AppColors.text.withOpacity(0.35), fontSize: 13)),
                    ]),
                  ),
                ..._cats.asMap().entries.map((entry) {
                  final i   = entry.key;
                  final cat = entry.value;
                  return _EditCatCard(
                    cat: cat,
                    palette: _palette,
                    icons: _icons,
                    onChanged: () => setState(() => _dirty = true),
                    onRemove: () async {
                      await WalletStore.instance.removeCustomCategory(i);
                      setState(() { _cats.removeAt(i); _dirty = false; });
                    },
                  );
                }),
                GestureDetector(
                  onTap: _addNew,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.accent.withOpacity(0.07),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.accent.withOpacity(0.2)),
                    ),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.add_rounded, size: 16, color: AppColors.accent),
                      const SizedBox(width: 6),
                      Text('Add new category', style: TextStyle(color: AppColors.accent, fontSize: 13, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ),
              ]),
            ),
          ),

          // Save button
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.text.withOpacity(0.07)))),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            child: SizedBox(
              width: double.infinity, height: 50,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: const LinearGradient(colors: [Color(0xFF9B88E8), Color(0xFF7B6BC8)]),
                  boxShadow: [BoxShadow(color: const Color(0xFF9B88E8).withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 4))],
                ),
                child: Material(color: Colors.transparent, child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _save,
                  child: Center(child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.check_rounded, color: AppColors.text, size: 18),
                    const SizedBox(width: 7),
                    Text('Save Changes', style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 0.3)),
                  ])),
                )),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditCatCard extends StatefulWidget {
  final Map<String, dynamic> cat;
  final List<Color> palette;
  final List<IconData> icons;
  final VoidCallback onChanged;
  final VoidCallback onRemove;
  const _EditCatCard({required this.cat, required this.palette, required this.icons, required this.onChanged, required this.onRemove});
  @override State<_EditCatCard> createState() => _EditCatCardState();
}

class _EditCatCardState extends State<_EditCatCard> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _amountCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl   = TextEditingController(text: widget.cat['name'] as String? ?? '');
    _amountCtrl = TextEditingController(text: widget.cat['dailyAmount'] == 0.0 ? '' : '${widget.cat['dailyAmount']}');
    _nameCtrl.addListener(_sync);
    _amountCtrl.addListener(_sync);
  }

  void _sync() {
    widget.cat['name']        = _nameCtrl.text;
    widget.cat['dailyAmount'] = double.tryParse(_amountCtrl.text.trim()) ?? 0.0;
    widget.onChanged();
  }

  @override
  void dispose() { _nameCtrl.dispose(); _amountCtrl.dispose(); super.dispose(); }

  void _showIconPicker(BuildContext context) {
    final color = widget.cat['color'] as Color;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 28),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: AppColors.bgDeep, borderRadius: BorderRadius.circular(24)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 36, height: 4, margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.18), borderRadius: BorderRadius.circular(2))),
          Text('Pick an Icon', style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Wrap(spacing: 12, runSpacing: 12, children: widget.icons.map((ic) {
            final sel = ic.codePoint == (widget.cat['icon'] as IconData).codePoint;
            return GestureDetector(
              onTap: () { setState(() { widget.cat['icon'] = ic; }); widget.onChanged(); Navigator.pop(context); },
              child: Container(
                width: 48, height: 48,
                decoration: BoxDecoration(
                  color: sel ? color.withOpacity(0.2) : AppColors.text.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: sel ? color.withOpacity(0.6) : Colors.transparent, width: 1.5),
                ),
                child: Icon(ic, color: sel ? color : AppColors.text.withOpacity(0.5), size: 22),
              ),
            );
          }).toList()),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color     = widget.cat['color'] as Color;
    final icon      = widget.cat['icon']  as IconData;
    final balance   = WalletStore.instance.getCategoryBalance(widget.cat['key'] as String);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.bgMid,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Header
        Row(children: [
          GestureDetector(
            onTap: () => _showIconPicker(context),
            child: Container(
              width: 38, height: 38,
              decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(10), border: Border.all(color: color.withOpacity(0.3))),
              child: Icon(icon, size: 19, color: color),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: TextField(
            controller: _nameCtrl,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.text),
            decoration: InputDecoration(
              hintText: 'Category name…',
              hintStyle: TextStyle(fontSize: 14, color: AppColors.text.withOpacity(0.3)),
              border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero,
            ),
          )),
          // Balance chip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(8)),
            child: Text('₱${balance.toStringAsFixed(2)}', style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 8),
          GestureDetector(onTap: widget.onRemove,
            child: Icon(Icons.delete_outline_rounded, size: 19, color: AppColors.text.withOpacity(0.3))),
        ]),

        const SizedBox(height: 10),

        // Color palette
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: widget.palette.map((c) {
            final sel = c.value == color.value;
            return GestureDetector(
              onTap: () { setState(() => widget.cat['color'] = c); widget.onChanged(); },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 130),
                width: 26, height: 26,
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: sel ? Colors.white : Colors.transparent, width: 2.5)),
                child: sel ? const Icon(Icons.check_rounded, size: 13, color: Colors.white) : null,
              ),
            );
          }).toList()),
        ),

        const SizedBox(height: 10),

        // Amount
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: AppColors.bg.withOpacity(0.4), borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.text.withOpacity(0.07))),
          child: Row(children: [
            Text('₱', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(width: 8),
            Expanded(child: TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.text),
              decoration: InputDecoration(
                hintText: '0.00 / day',
                hintStyle: TextStyle(fontSize: 13, color: AppColors.text.withOpacity(0.25)),
                border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero,
              ),
            )),
            Text('/ day', style: TextStyle(fontSize: 11, color: AppColors.text.withOpacity(0.35))),
          ]),
        ),
      ]),
    );
  }
}