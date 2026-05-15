import 'package:flutter/material.dart';
import 'dart:math' as math;
import '../constants/colors.dart';
import '../widgets/wallet/wallet_sheet.dart';
import '../store/wallet_store.dart'; // also imports SavingsPoint
import '../widgets/wallet/wallet_sheet.dart'
    hide WalletExpense, WalletExpenseStatus, WalletExpenseCategory, IndexedExpense, WalletSheet;
import '../constants/app_colors.dart';

// ─────────────────────────────────────────────────────────────
// Re-export public types so call-sites that imported them from
// wallet_screen.dart continue to compile without changes.
// ─────────────────────────────────────────────────────────────
export '../widgets/wallet/wallet_sheet.dart'
    show WalletExpense, WalletExpenseStatus, WalletExpenseCategory;

// ─────────────────────────────────────────────────────────────
// Private background-only data models
// ─────────────────────────────────────────────────────────────
// ─────────────────────────────────────────────────────────────
// Private background-only data models
// ─────────────────────────────────────────────────────────────
class _SavingsPoint {
  final String month;
  final double value;
  const _SavingsPoint(this.month, this.value);
}

// ─────────────────────────────────────────────────────────────
// Budget breakdown row model
// ─────────────────────────────────────────────────────────────
class _BudgetBreakdownRow {
  final String label;
  final IconData icon;
  final Color color;
  final double allocated; // total allocated this month (daily × school days)
  final double used;      // amount already used / accumulated
  const _BudgetBreakdownRow({
    required this.label,
    required this.icon,
    required this.color,
    required this.allocated,
    required this.used,
  });

  double get fraction => allocated <= 0 ? 0 : (used / allocated).clamp(0.0, 1.0);
  double get remaining => (allocated - used).clamp(0.0, double.infinity);
}

// ─────────────────────────────────────────────────────────────
// Screen
// ─────────────────────────────────────────────────────────────
class WalletScreen extends StatefulWidget {
  final ValueNotifier<int> tabNotifier;

  const WalletScreen({super.key, required this.tabNotifier});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  static const double _snapPeek = 0.18;
  static const double _snapHalf = 0.52;
  static const double _snapFull = 0.96;

  late DraggableScrollableController _sheetController;
  double _sheetSize = _snapPeek;
  

  ScrollController? _sheetScrollController;

  @override
  void initState() {
    super.initState();
    WalletStore.instance.load();
    _sheetController = DraggableScrollableController();
    _sheetController.addListener(() {
      if (mounted) setState(() => _sheetSize = _sheetController.size);
    });
    widget.tabNotifier.addListener(_onTabChanged);
    WalletStore.instance.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    widget.tabNotifier.removeListener(_onTabChanged);
    WalletStore.instance.removeListener(_onStoreChanged);
    _sheetController.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (!mounted) return;
    if (!WalletStore.instance.pendingOpenWallet) return;
    WalletStore.instance.clearPendingOpenWallet();
    if (!_sheetController.isAttached) return;
    _sheetController.animateTo(
      _snapHalf,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
    );
  }

  void _onTabChanged() {
    if (!mounted) return;
    if (widget.tabNotifier.value == 3) {
      WalletStore.instance.recomputeOverdue();
      return;
    }
    if (!_sheetController.isAttached) return;
    _resetScrollToTop();
    _sheetController.animateTo(
      _snapPeek,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  void _resetScrollToTop() {
    final sc = _sheetScrollController;
    if (sc == null || !sc.hasClients) return;
    try {
      if (sc.positions.isNotEmpty) {
        final pos = sc.positions.first;
        if (pos.pixels > pos.minScrollExtent) {
          sc.jumpTo(pos.minScrollExtent);
        }
      }
    } catch (_) {}
  }

  void _showAddCategorySheet(
      BuildContext context, WalletStore wallet) {
    final nameCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    Color selectedColor = const Color(0xFF9B88E8);
    IconData selectedIcon = Icons.folder_rounded;

    const palette = [
      Color(0xFF9B88E8), Color(0xFF3BBFA3), Color(0xFFE87070),
      Color(0xFFE8D870), Color(0xFF4A90D9), Color(0xFFE8A870),
      Color(0xFFF5A623), Color(0xFFB8E898),
    ];
    const icons = [
      Icons.folder_rounded, Icons.star_rounded, Icons.favorite_rounded,
      Icons.sports_esports_rounded, Icons.book_rounded, Icons.music_note_rounded,
      Icons.directions_run_rounded, Icons.shopping_bag_rounded,
      Icons.medical_services_rounded, Icons.home_rounded,
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 28),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
                color: AppColors.bgDeep,
                borderRadius: BorderRadius.circular(24)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(2))),
              Text('Add Category',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.text)),
              const SizedBox(height: 16),
              // Name
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                    color: AppColors.bgMid,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: AppColors.text.withOpacity(0.1))),
                child: TextField(
                  controller: nameCtrl,
                  style: TextStyle(
                      color: AppColors.text, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Category name',
                    hintStyle: TextStyle(
                        color: AppColors.text.withOpacity(0.3),
                        fontSize: 14),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Amount
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                    color: AppColors.bgMid,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: AppColors.text.withOpacity(0.1))),
                child: Row(children: [
                  Text('₱',
                      style: TextStyle(
                          color: selectedColor,
                          fontSize: 16,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(
                              decimal: true),
                      style: TextStyle(
                          color: AppColors.text,
                          fontSize: 14,
                          fontWeight: FontWeight.bold),
                      decoration: InputDecoration(
                        hintText: '0.00 / day',
                        hintStyle: TextStyle(
                            color: AppColors.text.withOpacity(0.3),
                            fontSize: 14),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              // Color palette
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: palette.map((c) {
                    final sel = c.value == selectedColor.value;
                    return GestureDetector(
                      onTap: () =>
                          setState(() => selectedColor = c),
                      child: AnimatedContainer(
                        duration:
                            const Duration(milliseconds: 130),
                        width: 28,
                        height: 28,
                        margin:
                            const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: sel
                                  ? Colors.white
                                  : Colors.transparent,
                              width: 2.5),
                        ),
                        child: sel
                            ? const Icon(Icons.check_rounded,
                                size: 14, color: Colors.white)
                            : null,
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),
              // Icon grid
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: icons.map((ic) {
                  final sel = ic == selectedIcon;
                  return GestureDetector(
                    onTap: () =>
                        setState(() => selectedIcon = ic),
                    child: AnimatedContainer(
                      duration:
                          const Duration(milliseconds: 130),
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: sel
                            ? selectedColor.withOpacity(0.2)
                            : AppColors.text.withOpacity(0.06),
                        borderRadius:
                            BorderRadius.circular(10),
                        border: Border.all(
                            color: sel
                                ? selectedColor
                                    .withOpacity(0.6)
                                : Colors.transparent,
                            width: 1.5),
                      ),
                      child: Icon(ic,
                          color: sel
                              ? selectedColor
                              : AppColors.text
                                  .withOpacity(0.5),
                          size: 20),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Text(
                wallet.categoryAccrualFromMonthStart
                    ? 'New categories accrue from the 1st of this month (calendar days). Change this under Edit Categories.'
                    : 'New categories accrue from when you finished wallet setup (${wallet.budgetAnchorDate.isEmpty ? 'today' : wallet.budgetAnchorDate}). Change under Edit Categories.',
                style: TextStyle(
                    fontSize: 11,
                    color: AppColors.text.withOpacity(0.45),
                    height: 1.35),
              ),
              const SizedBox(height: 16),
              // Save button
              GestureDetector(
                onTap: () async {
                  final name = nameCtrl.text.trim();
                  final daily = double.tryParse(
                          amountCtrl.text.trim()) ??
                      0.0;
                  if (name.isEmpty) return;
                  final key =
                      'custom_${DateTime.now().millisecondsSinceEpoch}';
                  await WalletStore.instance.addCustomCategory({
                    'key': key,
                    'name': name,
                    'iconCode': selectedIcon.codePoint,
                    'colorValue': selectedColor.value,
                    'dailyAmount': daily,
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: BorderRadius.circular(14)),
                  child: Center(
                      child: Text('Add Category',
                          style: TextStyle(
                              color: AppColors.bg,
                              fontSize: 15,
                              fontWeight: FontWeight.bold))),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  void _showEditPerDiemLineItems(BuildContext context) {
    final w = WalletStore.instance;
    final items = w.perDiemItems.map((e) => Map<String, dynamic>.from(e)).toList();
    if (items.isEmpty) {
      items.add({'name': '', 'value': 0.0, 'isPct': false});
    }
    final nameCtrls =
        items.map((m) => TextEditingController(text: '${m['name'] ?? ''}')).toList();
    final valCtrls = items
        .map((m) => TextEditingController(
            text: '${(m['value'] as num?)?.toDouble() ?? 0.0}'))
        .toList();

    void disposeCtrls() {
      for (final c in nameCtrls) {
        c.dispose();
      }
      for (final c in valCtrls) {
        c.dispose();
      }
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModal) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 28),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.bgDeep,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Per diem line items',
                      style: TextStyle(
                        color: AppColors.text,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Labels are for your reference. Amounts update your per diem daily total.',
                      style: TextStyle(
                        color: AppColors.text.withOpacity(0.45),
                        fontSize: 11,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(ctx).size.height * 0.45,
                      ),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: items.length,
                        itemBuilder: (_, i) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: TextField(
                                    controller: nameCtrls[i],
                                    style: TextStyle(
                                        color: AppColors.text, fontSize: 13),
                                    decoration: InputDecoration(
                                      hintText: 'Label',
                                      filled: true,
                                      fillColor: AppColors.bgMid,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: BorderSide.none,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: valCtrls[i],
                                    keyboardType: const TextInputType.numberWithOptions(
                                        decimal: true),
                                    style: TextStyle(
                                        color: AppColors.text, fontSize: 13),
                                    decoration: InputDecoration(
                                      hintText: '₱',
                                      filled: true,
                                      fillColor: AppColors.bgMid,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: BorderSide.none,
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: () {
                                    if (items.length <= 1) return;
                                    final nc = nameCtrls.removeAt(i);
                                    final vc = valCtrls.removeAt(i);
                                    items.removeAt(i);
                                    setModal(() {});
                                    nc.dispose();
                                    vc.dispose();
                                  },
                                  icon: Icon(Icons.remove_circle_outline_rounded,
                                      color: AppColors.danger.withOpacity(0.65),
                                      size: 22),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () {
                          items.add({'name': '', 'value': 0.0, 'isPct': false});
                          nameCtrls.add(TextEditingController());
                          valCtrls.add(TextEditingController(text: '0'));
                          setModal(() {});
                        },
                        icon: Icon(Icons.add_rounded, color: AppColors.accent, size: 18),
                        label: Text('Add line',
                            style: TextStyle(
                                color: AppColors.accent,
                                fontWeight: FontWeight.w600)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: () async {
                        final out = <Map<String, dynamic>>[];
                        for (var i = 0; i < items.length; i++) {
                          final v = double.tryParse(valCtrls[i].text.trim()) ?? 0.0;
                          out.add({
                            'name': nameCtrls[i].text.trim(),
                            'value': v,
                            'isPct': items[i]['isPct'] == true,
                          });
                        }
                        double total = 0;
                        for (final m in out) {
                          final v = (m['value'] as num).toDouble();
                          if (m['isPct'] == true) {
                            total += w.dailyAllowance * (v / 100.0);
                          } else {
                            total += v;
                          }
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        disposeCtrls();
                        await w.setPerDiemItems(out);
                        await w.setDailyBudgets(
                          perDiemDaily: total,
                          academicsDaily: w.academicsDaily,
                          discretionaryDaily: w.discretionaryDaily,
                          savingsDaily: w.savingsDaily,
                        );
                      },
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Center(
                          child: Text(
                            'Save',
                            style: TextStyle(
                              color: AppColors.bg,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(disposeCtrls);
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return ListenableBuilder(
      listenable: WalletStore.instance,
      builder: (context, _) {
        final wallet = WalletStore.instance;

        // ── Build budget breakdown rows ───────────────────
        final now = DateTime.now();
        final d = wallet.budgetAccrualDaysThrough(
            DateTime(now.year, now.month, now.day));
        final dMonth = wallet.budgetAccrualDaysThroughEndOfMonth(now);
        double alloc(double daily) => daily * d;

        final budgetRows = <_BudgetBreakdownRow>[
          _BudgetBreakdownRow(
            label: 'Per Diem',
            icon: Icons.fastfood_rounded,
            color: const Color(0xFFE87070),
            allocated: wallet.perDiemDaily * dMonth,
            used: wallet.perDiemImplicitConsumed + wallet.perDiemSpent,
          ),
          _BudgetBreakdownRow(
            label: 'Academics',
            icon: Icons.school_rounded,
            color: const Color(0xFF9B88E8),
            allocated: alloc(wallet.academicsDaily),
            used: wallet.academicsSpent,
          ),
          _BudgetBreakdownRow(
            label: 'Discretionary',
            icon: Icons.shopping_bag_rounded,
            color: const Color(0xFF4A90D9),
            allocated: alloc(wallet.discretionaryDaily),
            used: wallet.discretionarySpent,
          ),
          _BudgetBreakdownRow(
            label: 'Savings',
            icon: Icons.savings_rounded,
            color: const Color(0xFF3BBFA3),
            allocated: alloc(wallet.savingsDaily),
            used: wallet.savingsSpent,
          ),
          for (final cat in wallet.customCategories)
            _BudgetBreakdownRow(
              label: cat['name'] as String? ?? 'Custom',
              icon: IconData(
                cat['iconCode'] as int? ?? Icons.folder_rounded.codePoint,
                fontFamily: 'MaterialIcons',
              ),
              color: Color(cat['colorValue'] as int? ?? 0xFF9B88E8),
              allocated: alloc((cat['dailyAmount'] as num?)?.toDouble() ?? 0.0),
              used: wallet.customCategorySpent(cat['key'] as String),
            ),
        ];

    return Stack(
      children: [
        // ── BACKGROUND ────────────────────────────────────────
        Positioned.fill(
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: Padding(
              padding: EdgeInsets.only(bottom: screenHeight * _sheetSize),
             child: _WalletBackground(
                dailyAllowance:     wallet.dailyAllowance,
                dailyRemaining:     wallet.dailyRemaining,
                savings:            wallet.savings,
                monthlyBudget:      wallet.monthlyBudget,
                budgetUsedFraction: wallet.budgetUsedFraction,
                monthlySpent:       wallet.monthlySpent,
                savingsHistory:     wallet.savingsHistory,
                monthlySpendHistory: wallet.monthlySpendHistory,
                budgetBreakdownRows: budgetRows,
                customCategories:   wallet.customCategories,
                onEditPerDiemLineItems: () => _showEditPerDiemLineItems(context),
                onEditCategory: (key, name, daily) async {
                  // Handle built-in categories
                  if (key == 'perDiem') {
                    _showEditPerDiemLineItems(context);
                    return;
                  }
                  if (key == 'academics') {
                    await WalletStore.instance.setAcademicsDaily(daily);
                    return;
                  }
                  if (key == 'discretionary') {
                    await WalletStore.instance.setDiscretionaryDaily(daily);
                    return;
                  }
                  if (key == 'savings') {
                    await WalletStore.instance.setSavingsDaily(daily);
                    return;
                  }
                  // Handle custom categories
                  final idx = wallet.customCategories
                      .indexWhere((c) => c['key'] == key);
                  if (idx < 0) return;
                  final updated = Map<String, dynamic>.from(
                      wallet.customCategories[idx]);
                  updated['name'] = name;
                  updated['dailyAmount'] = daily;
                  await WalletStore.instance
                      .updateCustomCategory(idx, updated);
                },
                onRemoveCategory: (key) async {
                  final idx = wallet.customCategories
                      .indexWhere((c) => c['key'] == key);
                  if (idx >= 0) {
                    await WalletStore.instance
                        .removeCustomCategory(idx);
                  }
                },
                onAddCategory: () =>
                    _showAddCategorySheet(context, wallet),
              ),
            ),
          ),
        ),

        // ── DRAGGABLE WALLET SHEET ────────────────────────────
       DraggableScrollableSheet(
        controller: _sheetController,
        initialChildSize: _snapPeek,
        minChildSize: _snapPeek,
        maxChildSize: _snapFull,
        snap: true,
        snapSizes: const [_snapPeek, _snapHalf, _snapFull],
        snapAnimationDuration: const Duration(milliseconds: 280),
        shouldCloseOnMinExtent: false,
        builder: (context, scrollController) {
            _sheetScrollController = scrollController;
            return DecoratedBox(
              decoration: const BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 16,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(28),
                  topRight: Radius.circular(28),
                ),
               child: ColoredBox(
                  color: AppColors.text,
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: WalletSheet(
                    scrollController: scrollController,
                   
                    dailyAllowance: wallet.dailyAllowance,
                    savings: wallet.savings,
                    monthlyBudget: wallet.monthlyBudget,
                    budgetUsed: wallet.budgetUsedFraction,
                    upcoming: [
                      for (int i = 0; i < wallet.expenses.length; i++)
                        if (wallet.expenses[i].status == WalletExpenseStatus.unpaid ||
                            wallet.expenses[i].status == WalletExpenseStatus.overdue)
                          IndexedExpense(expense: wallet.expenses[i], storeIndex: i),
                    ],
                   recent: [
                    for (int i = 0; i < wallet.expenses.length; i++)
                      if (wallet.expenses[i].status == WalletExpenseStatus.paid)
                        IndexedExpense(expense: wallet.expenses[i], storeIndex: i),
                  ],
                    savingsLog: wallet.savingsLog,
                    onTogglePaid: (index) =>
                        WalletStore.instance.toggleExpensePaidUnpaid(index),
                    onDeleteExpense: (index) =>
                        WalletStore.instance.removeExpense(index),
                    onAddToSavings: (amount, note) =>
                        WalletStore.instance.addToSavings(amount, note: note),
                    onWithdrawFromSavings: (amount, note) =>
                        WalletStore.instance.withdrawFromSavings(amount, note: note),
                    onClearSavingsLog: () =>
                        WalletStore.instance.clearSavingsLog(),
                    onAddExpense: (expense) =>
                        WalletStore.instance.addExpense(expense),
                 ),
                  ),
                ),
              ),
            );
          },
        ),

        // ── NAV BAR TOUCH BLOCKER ────────────────────────────
        const Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 56,
          child: AbsorbPointer(absorbing: true),
        ),
      ],
    );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Background
// ─────────────────────────────────────────────────────────────
class _WalletBackground extends StatelessWidget {
  
  final double dailyAllowance;
  final double dailyRemaining;
  final double savings;
  final double monthlyBudget;
  final double budgetUsedFraction;
  final double monthlySpent;
 final List<SavingsPoint> savingsHistory;
  final List<MonthlySpendPoint> monthlySpendHistory;
  final List<_BudgetBreakdownRow> budgetBreakdownRows;
  final List<Map<String, dynamic>> customCategories;
  final VoidCallback onEditPerDiemLineItems;
  final void Function(String key, String name, double daily) onEditCategory;
  final void Function(String key) onRemoveCategory;
  final VoidCallback onAddCategory;
  

  const _WalletBackground({
    required this.dailyAllowance,
    required this.dailyRemaining,
    required this.savings,
    required this.monthlyBudget,
    required this.budgetUsedFraction,
    required this.monthlySpent,
    required this.savingsHistory,
    required this.monthlySpendHistory,
    required this.budgetBreakdownRows,
    required this.customCategories,
    required this.onEditPerDiemLineItems,
    required this.onEditCategory,
    required this.onRemoveCategory,
    required this.onAddCategory,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Summary cards row ─────────────────────────────
          Row(
            children: [
              Expanded(
                child: _SummaryCard(
                  icon: Icons.credit_card_rounded,
                  iconColor: AppColors.link,
                  title: 'Daily Allowance',
                  value: '₱${dailyAllowance.toStringAsFixed(2)}',
                  subtitle: dailyRemaining >= 0
                      ? '₱${dailyRemaining.toStringAsFixed(2)} left today'
                      : '₱${(-dailyRemaining).toStringAsFixed(2)} over today',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SummaryCard(
                  icon: Icons.savings_rounded,
                  iconColor: const Color(0xFF3BBFA3),
                  title: 'Savings',
                  value: '₱${savings.toStringAsFixed(2)}',
                  subtitle: 'Total saved',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SummaryCard(
                  icon: Icons.account_balance_wallet_rounded,
                  iconColor: budgetUsedFraction >= 1.0
                      ? const Color(0xFFE87070)
                      : budgetUsedFraction >= 0.8
                          ? const Color(0xFFF5A623)
                          : const Color(0xFF9B88E8),
                  title: 'Monthly Budget',
                  value: '₱${monthlyBudget.toStringAsFixed(2)}',
                  subtitle: null,
                  showProgress: true,
                  progressValue: budgetUsedFraction,
                  progressColor: budgetUsedFraction >= 1.0
                      ? const Color(0xFFE87070)
                      : budgetUsedFraction >= 0.8
                          ? const Color(0xFFF5A623)
                          : const Color(0xFF9B88E8),
                  progressLabel: monthlyBudget > 0
                      ? '₱${monthlySpent.toStringAsFixed(2)} spent'
                      : 'Not set',
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // ── Budget Breakdown ──────────────────────────────
          // ── Category Manager ──────────────────────────────
          _CategoryManagerSection(
            budgetRows: budgetBreakdownRows,
            customCategories: customCategories,
            onEditPerDiemLineItems: onEditPerDiemLineItems,
            onEditCategory: onEditCategory,
            onRemoveCategory: onRemoveCategory,
            onAddCategory: onAddCategory,
          ),

          const SizedBox(height: 16),

          // ── Monthly Spending History line chart ───────────
          _SectionCard(
            title: 'Monthly Spending History',
            child: monthlySpendHistory.isEmpty
                ? const _EmptyState(
                    icon: Icons.bar_chart_rounded,
                    message: 'History builds at each month rollover',
                  )
                : _MonthlySpendLineChart(points: monthlySpendHistory),
          ),


          const SizedBox(height: 16),

          // ── Savings overview line graph ───────────────────
          _SectionCard(
            title: 'Savings Overview',
            child: savingsHistory.isEmpty
                ? const _EmptyState(
                    icon: Icons.show_chart_rounded,
                    message: 'No savings recorded yet',
                  )
                : _SavingsLineChart(points: savingsHistory),
          ),

          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Category Manager section — edit/remove/add all categories
// ─────────────────────────────────────────────────────────────
class _CategoryManagerSection extends StatelessWidget {
  
  final List<_BudgetBreakdownRow> budgetRows;
  final List<Map<String, dynamic>> customCategories;
  final VoidCallback onEditPerDiemLineItems;
  final void Function(String key, String name, double daily) onEditCategory;
  final void Function(String key) onRemoveCategory;
  final VoidCallback onAddCategory;

  const _CategoryManagerSection({
    required this.budgetRows,
    required this.customCategories,
    required this.onEditPerDiemLineItems,
    required this.onEditCategory,
    required this.onRemoveCategory,
    required this.onAddCategory,
  });

  @override
  Widget build(BuildContext context) {
   // Determine which labels belong to custom categories for edit/remove support
    final customKeys = { for (final c in customCategories) (c['name'] as String? ?? 'Custom'): c };

    final visibleRows = budgetRows;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.bgMid,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.text.withOpacity(0.08)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Category Balances',
                style: TextStyle(
                    color: AppColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.bold)),
            GestureDetector(
              onTap: onAddCategory,
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.accent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.add_rounded,
                      size: 14, color: AppColors.accent),
                  const SizedBox(width: 4),
                  Text('Add',
                      style: TextStyle(
                          color: AppColors.accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (visibleRows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Center(
              child: Text(
                'No active categories.\nComplete onboarding to set up your budget.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: AppColors.text.withOpacity(0.3),
                    fontSize: 13),
              ),
            ),
          )
        else
          ...visibleRows.map((row) {
           final cat = customKeys[row.label];
            final isCustom = cat != null;
            final key = isCustom
                ? cat['key'] as String
                : switch (row.label) {
                    'Academics' => 'academics',
                    'Discretionary' => 'discretionary',
                    'Savings' => 'savings',
                    'Per Diem' => 'perDiem',
                    _ => row.label.toLowerCase(),
                  };
            final daily = isCustom
                ? (cat['dailyAmount'] as num?)?.toDouble() ?? 0.0
                : switch (row.label) {
                    'Academics' => WalletStore.instance.academicsDaily,
                    'Discretionary' => WalletStore.instance.discretionaryDaily,
                    'Savings' => WalletStore.instance.savingsDaily,
                    'Per Diem' => WalletStore.instance.perDiemDaily,
                    _ => 0.0,
                  };
            return _CategoryBalanceTile(
              icon: row.icon,
              color: row.color,
              label: row.label,
              balance: WalletStore.instance.getCategoryBalance(key),
              dailyRate: daily,
              isBuiltIn: !isCustom,
              onEdit: row.label == 'Per Diem'
                  ? onEditPerDiemLineItems
                  : () => _showEditSheet(
                      context, key, row.label, daily, row.color, onEditCategory),
              onRemove: isCustom ? () => onRemoveCategory(key) : null,
              allocated: row.allocated,
              used: row.used,
            );
          }),
      ]),
    );
  }

  void _showEditSheet(
    BuildContext context,
    String key,
    String currentName,
    double currentDaily,
    Color color,
    void Function(String, String, double) onEdit,
  ) {
    final nameCtrl =
        TextEditingController(text: currentName);
    final amountCtrl = TextEditingController(
        text: currentDaily > 0
            ? currentDaily.toStringAsFixed(2)
            : '');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 28),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
              color: AppColors.bgDeep,
              borderRadius: BorderRadius.circular(24)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(2))),
            Text('Edit Category',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.text)),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                  color: AppColors.bgMid,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppColors.text.withOpacity(0.1))),
              child: TextField(
                controller: nameCtrl,
                style: TextStyle(
                    color: AppColors.text, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Category name',
                  hintStyle: TextStyle(
                      color: AppColors.text.withOpacity(0.3),
                      fontSize: 14),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                  color: AppColors.bgMid,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppColors.text.withOpacity(0.1))),
              child: Row(children: [
                Text('₱',
                    style: TextStyle(
                        color: color,
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(
                            decimal: true),
                    style: TextStyle(
                        color: AppColors.text,
                        fontSize: 14,
                        fontWeight: FontWeight.bold),
                    decoration: InputDecoration(
                      hintText: '0.00 / day',
                      hintStyle: TextStyle(
                          color: AppColors.text.withOpacity(0.3),
                          fontSize: 14),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: () {
                final name = nameCtrl.text.trim();
                final daily =
                    double.tryParse(amountCtrl.text.trim()) ??
                        currentDaily;
                if (name.isNotEmpty) {
                  onEdit(key, name, daily);
                }
                Navigator.pop(context);
              },
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(14)),
                child: Center(
                    child: Text('Save Changes',
                        style: TextStyle(
                            color: AppColors.bg,
                            fontSize: 15,
                            fontWeight: FontWeight.bold))),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Category balance tile — bar style (like Budget Breakdown)
// ─────────────────────────────────────────────────────────────
class _CategoryBalanceTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final double balance;
  final double dailyRate;
  final bool isBuiltIn;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;
  final double allocated;
  final double used;

  const _CategoryBalanceTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.balance,
    required this.dailyRate,
    required this.isBuiltIn,
    required this.onEdit,
    required this.onRemove,
    required this.allocated,
    required this.used,
  });

  @override
  Widget build(BuildContext context) {
    final isOver   = used > allocated && allocated > 0;
    final barColor = isOver ? const Color(0xFFE87070) : color;
    final fraction = allocated <= 0
        ? 0.0
        : (used / allocated).clamp(0.02, 1.0);
    final pctLabel = allocated <= 0
        ? ''
        : '${((used / allocated) * 100).round()}% used';

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 14),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: AppColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (pctLabel.isNotEmpty) ...[
                Text(
                  pctLabel,
                  style: TextStyle(
                    color: barColor.withOpacity(0.85),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  allocated <= 0
                      ? 'Not set'
                      : isOver
                          ? '₱${(used - allocated).toStringAsFixed(2)} over'
                          : '₱${balance.toStringAsFixed(2)} left',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isOver
                        ? const Color(0xFFE87070)
                        : AppColors.text.withOpacity(0.55),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '₱${allocated.toStringAsFixed(0)}',
                style: TextStyle(
                  color: AppColors.text.withOpacity(0.35),
                  fontSize: 11,
                ),
              ),
             const SizedBox(width: 8),
              GestureDetector(
                onTap: onEdit,
                child: Icon(Icons.edit_rounded,
                    size: 16,
                    color: AppColors.text.withOpacity(0.4)),
              ),
              if (!isBuiltIn) ...[
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: onRemove,
                  child: Icon(Icons.remove_circle_outline_rounded,
                      size: 16,
                      color: const Color(0xFFE87070).withOpacity(0.7)),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Stack(
            children: [
              Container(
                height: 7,
                decoration: BoxDecoration(
                  color: AppColors.text.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              FractionallySizedBox(
                widthFactor: fraction,
                child: Container(
                  height: 7,
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: BorderRadius.circular(4),
                    boxShadow: [
                      BoxShadow(
                        color: barColor.withOpacity(0.45),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            allocated <= 0
                ? '—'
                : '₱${used.toStringAsFixed(2)} of ₱${allocated.toStringAsFixed(2)} allocated',
            style: TextStyle(
              color: AppColors.text.withOpacity(0.35),
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Budget Breakdown section widget
// ─────────────────────────────────────────────────────────────
class _BudgetBreakdownSection extends StatelessWidget {
  final List<_BudgetBreakdownRow> rows;

  const _BudgetBreakdownSection({required this.rows});

  @override
  Widget build(BuildContext context) {
    final allZero = rows.every((r) => r.allocated <= 0);
    if (allZero) {
      return const _EmptyState(
        icon: Icons.pie_chart_outline_rounded,
        message: 'Complete onboarding to see your budget breakdown',
      );
    }

    return Column(
      children: rows.map((row) => _BudgetBreakdownRowWidget(row: row)).toList(),
    );
  }
}

class _BudgetBreakdownRowWidget extends StatelessWidget {
  final _BudgetBreakdownRow row;

  const _BudgetBreakdownRowWidget({required this.row});

  @override
  Widget build(BuildContext context) {
    final isOver   = row.used > row.allocated && row.allocated > 0;
    final barColor = isOver ? const Color(0xFFE87070) : row.color;

    // 2% minimum sliver so the track is visible even at 0 spend
    final displayFraction = row.allocated <= 0
        ? 0.0
        : row.fraction.clamp(0.02, 1.0);

    final pctLabel = row.allocated <= 0
        ? ''
        : '${(row.fraction * 100).round()}% used';

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Label row ──────────────────────────────────────
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: row.color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(row.icon, color: row.color, size: 14),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  row.label,
                  style: TextStyle(
                    color: AppColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (pctLabel.isNotEmpty) ...[
                Text(
                  pctLabel,
                  style: TextStyle(
                    color: barColor.withOpacity(0.85),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
              ],
             Flexible(
                child: Text(
                  row.allocated <= 0
                      ? 'Not set'
                      : isOver
                          ? '₱${(row.used - row.allocated).toStringAsFixed(2)} over'
                          : '₱${row.remaining.toStringAsFixed(2)} left',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isOver
                        ? const Color(0xFFE87070)
                        : AppColors.text.withOpacity(0.55),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '₱${row.allocated.toStringAsFixed(0)}',
                style: TextStyle(
                  color: AppColors.text.withOpacity(0.35),
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // ── Progress bar ───────────────────────────────────
          Stack(
            children: [
              Container(
                height: 7,
                decoration: BoxDecoration(
                  color: AppColors.text.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              FractionallySizedBox(
                widthFactor: displayFraction,
                child: Container(
                  height: 7,
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: BorderRadius.circular(4),
                    boxShadow: [
                      BoxShadow(
                        color: barColor.withOpacity(0.45),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // ── Sub-label ──────────────────────────────────────
          Text(
            row.allocated <= 0
                ? '—'
                : '₱${row.used.toStringAsFixed(2)} of ₱${row.allocated.toStringAsFixed(2)} allocated',
            style: TextStyle(
              color: AppColors.text.withOpacity(0.35),
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Summary card (top row — navy background)
// ─────────────────────────────────────────────────────────────
class _SummaryCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String value;
  final String? subtitle;
  final bool showProgress;
  final double progressValue;
  final String? progressLabel;
  final Color? progressColor;

  const _SummaryCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.value,
    this.subtitle,
    this.showProgress = false,
    this.progressValue = 0,
    this.progressLabel,
    this.progressColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.bgMid,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.text.withOpacity(0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: iconColor, size: 14),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: AppColors.text.withOpacity(0.7),
                    fontSize: 10,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              color: AppColors.text,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 24,
            child: showProgress
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: progressValue,
                          minHeight: 4,
                          backgroundColor: AppColors.text.withOpacity(0.12),
                          valueColor: AlwaysStoppedAnimation<Color>(
                              progressColor ?? const Color(0xFFE87070)),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        progressLabel ?? '',
                        style: TextStyle(
                          color: AppColors.text.withOpacity(0.5),
                          fontSize: 9,
                        ),
                      ),
                    ],
                  )
                : Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      subtitle ?? '',
                      style: TextStyle(
                        color: AppColors.text.withOpacity(0.5),
                        fontSize: 10,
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
// Section card wrapper
// ─────────────────────────────────────────────────────────────
class _SectionCard extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.child,
    this.action,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.bgMid,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.text.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (action != null)
                GestureDetector(
                  onTap: onAction,
                  child: Text(
                    action!,
                    style: TextStyle(
                      color: AppColors.accent,
                      fontSize: 12,
                      decoration: TextDecoration.underline,
                      decorationColor: AppColors.accent,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Monthly Spending History line chart
// ─────────────────────────────────────────────────────────────
class _MonthlySpendLineChart extends StatelessWidget {
  final List<MonthlySpendPoint> points;
  const _MonthlySpendLineChart({required this.points});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 150,
      child: CustomPaint(
        painter: _MonthlySpendLinePainter(points: points),
        child: Container(),
      ),
    );
  }
}

class _MonthlySpendLinePainter extends CustomPainter {
  final List<MonthlySpendPoint> points;
  const _MonthlySpendLinePainter({required this.points});

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    const leftPad   = 36.0;
    const bottomPad = 20.0;
    final chartW = size.width - leftPad;
    final chartH = size.height - bottomPad;

    double maxVal = 0;
    for (final p in points) {
      if (p.spent  > maxVal) maxVal = p.spent;
      if (p.budget > maxVal) maxVal = p.budget;
    }
    if (maxVal <= 0) maxVal = 1000;
    maxVal = (maxVal * 1.15).ceilToDouble();

    double yOf(double v) =>
        chartH - (v / maxVal * chartH).clamp(0.0, chartH);

    double xOf(int i) => points.length == 1
        ? leftPad + chartW / 2
        : leftPad + (i / (points.length - 1)) * chartW;

    final gridPaint = Paint()
      ..color = AppColors.text.withOpacity(0.08)
      ..strokeWidth = 1;

    final labelStyle = TextStyle(
      color: AppColors.text.withOpacity(0.35),
      fontSize: 8,
    );

    for (int g = 0; g <= 4; g++) {
      final v = maxVal * g / 4;
      final y = yOf(v);
      canvas.drawLine(Offset(leftPad, y), Offset(size.width, y), gridPaint);
      final label = v >= 1000
          ? '${(v / 1000).toStringAsFixed(1)}k'
          : v.toStringAsFixed(0);
      final tp = TextPainter(
        text: TextSpan(text: label, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y - 5));
    }

    for (int i = 0; i < points.length; i++) {
      final tp = TextPainter(
        text: TextSpan(text: points[i].month, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(xOf(i) - tp.width / 2, size.height - 14));
    }

    final budgetPts = <Offset>[
      for (int i = 0; i < points.length; i++)
        Offset(xOf(i), yOf(points[i].budget)),
    ];
    final budgetPaint = Paint()
      ..color = const Color(0xFF9B88E8).withOpacity(0.55)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    const dashLen = 5.0;
    const gapLen  = 4.0;
    for (int i = 0; i < budgetPts.length - 1; i++) {
      final a = budgetPts[i];
      final b = budgetPts[i + 1];
      final dx = b.dx - a.dx;
      final dy = b.dy - a.dy;
      final dist = math.sqrt(dx * dx + dy * dy);
      double drawn = 0;
      bool drawing = true;
      while (drawn < dist) {
        final seg = math.min(drawing ? dashLen : gapLen, dist - drawn);
        final t0 = drawn / dist;
        final t1 = (drawn + seg) / dist;
        if (drawing) {
          canvas.drawLine(
            Offset(a.dx + dx * t0, a.dy + dy * t0),
            Offset(a.dx + dx * t1, a.dy + dy * t1),
            budgetPaint,
          );
        }
        drawn += seg;
        drawing = !drawing;
      }
    }

    final spentPts = <Offset>[
      for (int i = 0; i < points.length; i++)
        Offset(xOf(i), yOf(points[i].spent)),
    ];

    final fillPath = Path();
    final linePath = Path();

    fillPath.moveTo(spentPts[0].dx, chartH);
    fillPath.lineTo(spentPts[0].dx, spentPts[0].dy);
    linePath.moveTo(spentPts[0].dx, spentPts[0].dy);

    for (int i = 1; i < spentPts.length; i++) {
      final cp1 = Offset(
          (spentPts[i - 1].dx + spentPts[i].dx) / 2, spentPts[i - 1].dy);
      final cp2 =
          Offset((spentPts[i - 1].dx + spentPts[i].dx) / 2, spentPts[i].dy);
      linePath.cubicTo(
          cp1.dx, cp1.dy, cp2.dx, cp2.dy, spentPts[i].dx, spentPts[i].dy);
      fillPath.cubicTo(
          cp1.dx, cp1.dy, cp2.dx, cp2.dy, spentPts[i].dx, spentPts[i].dy);
    }
    fillPath.lineTo(spentPts.last.dx, chartH);
    fillPath.close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.accent.withOpacity(0.30), AppColors.accent.withOpacity(0.0)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );
    canvas.drawPath(
      linePath,
      Paint()
        ..color = AppColors.accent
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    for (final pt in spentPts) {
      canvas.drawCircle(pt, 3, Paint()..color = AppColors.accent);
      canvas.drawCircle(
          pt, 3,
          Paint()
            ..color = AppColors.text
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter _) => true;
}


// ─────────────────────────────────────────────────────────────
// Savings line chart
// ─────────────────────────────────────────────────────────────
class _SavingsLineChart extends StatelessWidget {
  final List<SavingsPoint> points;
  const _SavingsLineChart({required this.points});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 150,
      child: CustomPaint(
        painter: _SavingsLinePainter(points: points),
        child: Container(),
      ),
    );
  }
}

class _SavingsLinePainter extends CustomPainter {
  final List<SavingsPoint> points;
  const _SavingsLinePainter({required this.points});

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    final gridValues = [0.0, 10.0, 100.0, 1000.0, 10000.0];
    const maxVal = 10000.0;
    const leftPad = 36.0;
    const bottomPad = 20.0;
    final chartW = size.width - leftPad;
    final chartH = size.height - bottomPad;

    double logY(double v) {
      if (v <= 0) return chartH;
      final logMax = math.log(maxVal + 1);
      final logV = math.log(v + 1);
      return chartH - (logV / logMax) * chartH;
    }

    final gridPaint = Paint()
      ..color = AppColors.text.withOpacity(0.08)
      ..strokeWidth = 1;

    final labelStyle = TextStyle(
      color: AppColors.text.withOpacity(0.35),
      fontSize: 8,
    );

    for (final v in gridValues) {
      final y = logY(v);
      canvas.drawLine(Offset(leftPad, y), Offset(size.width, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
            text: v >= 1000
                ? '${(v / 1000).toStringAsFixed(0)}k'
                : v.toStringAsFixed(0),
            style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y - 5));
    }

    for (int i = 0; i < points.length; i++) {
      final x = points.length == 1
          ? leftPad + chartW / 2
          : leftPad + (i / (points.length - 1)) * chartW;
      final tp = TextPainter(
        text: TextSpan(text: points[i].month, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, size.height - 14));
    }

    final path = Path();
    final fillPath = Path();
    final pts = <Offset>[];

    for (int i = 0; i < points.length; i++) {
      final x = points.length == 1
          ? leftPad + chartW / 2
          : leftPad + (i / (points.length - 1)) * chartW;
      final y = logY(points[i].value);
      pts.add(Offset(x, y));
    }

    path.moveTo(pts[0].dx, pts[0].dy);
    fillPath.moveTo(pts[0].dx, chartH);
    fillPath.lineTo(pts[0].dx, pts[0].dy);

    for (int i = 1; i < pts.length; i++) {
      final cp1 = Offset((pts[i - 1].dx + pts[i].dx) / 2, pts[i - 1].dy);
      final cp2 = Offset((pts[i - 1].dx + pts[i].dx) / 2, pts[i].dy);
      path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, pts[i].dx, pts[i].dy);
      fillPath.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, pts[i].dx, pts[i].dy);
    }

    fillPath.lineTo(pts.last.dx, chartH);
    fillPath.close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.accent.withOpacity(0.35),
            AppColors.accent.withOpacity(0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.accent
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    for (final pt in pts) {
      canvas.drawCircle(pt, 3, Paint()..color = AppColors.accent);
      canvas.drawCircle(pt, 3,
          Paint()
            ..color = AppColors.text
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter _) => true;
}

// ─────────────────────────────────────────────────────────────
// Empty state (background cards)
// ─────────────────────────────────────────────────────────────
class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  const _EmptyState({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: AppColors.text.withOpacity(0.12)),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.text.withOpacity(0.3), fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
