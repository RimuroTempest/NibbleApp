import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/wallet/wallet_sheet.dart';
import '../models/app_notification.dart';
import 'auth_store.dart';
import 'task_store.dart';

// ─────────────────────────────────────────────────────────────
// Storage key
// ─────────────────────────────────────────────────────────────
String get _kWalletData => AuthStore.instance.scopedKey('wallet_data');
// ─────────────────────────────────────────────────────────────
// Savings history point
// ─────────────────────────────────────────────────────────────
class SavingsPoint {
  final String month; // e.g. "Jan", "Feb"
  final double value;
  const SavingsPoint(this.month, this.value);

  Map<String, dynamic> toJson() => {'month': month, 'value': value};
  factory SavingsPoint.fromJson(Map<String, dynamic> j) =>
      SavingsPoint(j['month'] as String, (j['value'] as num).toDouble());
}

// ─────────────────────────────────────────────────────────────
// Savings log entry — one record per addToSavings() call
// ─────────────────────────────────────────────────────────────
class SavingsEntry {
  final double amount;
  final DateTime date;
  final String? note;

  const SavingsEntry({required this.amount, required this.date, this.note});

  Map<String, dynamic> toJson() => {
    'amount': amount,
    'date': date.toIso8601String(),
    if (note != null) 'note': note,
  };

  factory SavingsEntry.fromJson(Map<String, dynamic> j) => SavingsEntry(
    amount: (j['amount'] as num).toDouble(),
    date: DateTime.parse(j['date'] as String),
    note: j['note'] as String?,
  );
}

// ─────────────────────────────────────────────────────────────
// Monthly spend history point
// ─────────────────────────────────────────────────────────────
class MonthlySpendPoint {
  final String month; // e.g. "Jan 25", keyed by "yyyy-M" internally
  final double spent;
  final double budget;
  const MonthlySpendPoint(this.month, this.spent, this.budget);

  Map<String, dynamic> toJson() =>
      {'month': month, 'spent': spent, 'budget': budget};
  factory MonthlySpendPoint.fromJson(Map<String, dynamic> j) =>
      MonthlySpendPoint(
        j['month'] as String,
        (j['spent'] as num).toDouble(),
        (j['budget'] as num).toDouble(),
      );
}

// ─────────────────────────────────────────────────────────────
// WalletStore
// ─────────────────────────────────────────────────────────────
class WalletStore extends ChangeNotifier {
  WalletStore._();
  static final WalletStore instance = WalletStore._();

  double _dailyAllowance = 0.0;
  double _savings        = 0.0;
  double _monthlyBudget  = 0.0;
  final List<WalletExpense>      _expenses            = [];
  final List<SavingsPoint>       _savingsHistory      = [];
  final List<SavingsEntry>       _savingsLog          = [];
  final List<MonthlySpendPoint>  _monthlySpendHistory = [];
  String? _loadedUserId;
  bool _onboardingComplete = false;
  double _originalAllowanceAmount = 0.0;
  String _allowanceFrequency = 'daily';
  final Map<String, double> _categoryBudgets = {};
  List<Map<String, dynamic>> _perDiemItems = [];
  List<int> _schoolDays = [];
  double _perDiemDaily       = 0.0;
  double _academicsDaily     = 0.0;
  double _discretionaryDaily = 0.0;
  double _savingsDaily       = 0.0;
  final Map<String, double> _categoryBalances = {};
  String _lastAccumulationDate = '';

  // ── Pending open-wallet signal ────────────────────────────
  // Set by requestOpenWallet(); cleared by wallet_screen after it acts on it.
  bool _pendingOpenWallet = false;
  bool get pendingOpenWallet => _pendingOpenWallet;

  void requestOpenWallet() {
    _pendingOpenWallet = true;
    notifyListeners();
  }

  void clearPendingOpenWallet() {
    _pendingOpenWallet = false;
    // No notifyListeners needed — caller drives the rebuild.
  }

  // ── Notification helper ───────────────────────────────────
  void _pushNotif(AppNotification notif) {
    TaskStore.instance.addWalletNotification(notif);
  }

  // Fires budget and daily warning/exceeded notifications after a payment.
  // Stable IDs ensure each fires at most once per day/month.
  void _checkBudgetAndDailyWarnings() {
    final now      = DateTime.now();
    final monthStr = '${now.year}-${now.month}';
    final dayStr   = '${now.year}-${now.month}-${now.day}';

    // Monthly budget
    if (_monthlyBudget > 0) {
      final fraction = _monthlySpentAccum / _monthlyBudget;
      if (fraction >= 1.0) {
        _pushNotif(AppNotification(
          id:       'wallet_budget_exceeded_${monthStr}',
          type:     NotificationType.walletBudgetExceeded,
          sourceId: monthStr,
          title:    'Monthly Budget Exceeded',
          subtitle: '₱${_monthlySpentAccum.toStringAsFixed(2)} of ₱${_monthlyBudget.toStringAsFixed(2)}',
          detail:   'You have exceeded your monthly budget.',
        ));
      } else if (fraction >= 0.8) {
        _pushNotif(AppNotification(
          id:       'wallet_budget_warning_${monthStr}',
          type:     NotificationType.walletBudgetWarning,
          sourceId: monthStr,
          title:    'Budget at 80%',
          subtitle: '₱${_monthlySpentAccum.toStringAsFixed(2)} of ₱${_monthlyBudget.toStringAsFixed(2)}',
          detail:   'You have used 80% of your monthly budget.',
        ));
      }
    }

    // Daily allowance
    if (_dailyAllowance > 0) {
      final fraction = _todaySpentAccum / _dailyAllowance;
      if (fraction > 1.0) {
        _pushNotif(AppNotification(
          id:       'wallet_daily_exceeded_${dayStr}',
          type:     NotificationType.walletDailyExceeded,
          sourceId: dayStr,
          title:    'Daily Allowance Exceeded',
          subtitle: '₱${_todaySpentAccum.toStringAsFixed(2)} of ₱${_dailyAllowance.toStringAsFixed(2)}',
          detail:   'You have exceeded today\'s daily allowance.',
        ));
      } else if (fraction >= 0.8) {
        _pushNotif(AppNotification(
          id:       'wallet_daily_warning_${dayStr}',
          type:     NotificationType.walletDailyWarning,
          sourceId: dayStr,
          title:    'Daily Allowance at 80%',
          subtitle: '₱${_todaySpentAccum.toStringAsFixed(2)} of ₱${_dailyAllowance.toStringAsFixed(2)}',
          detail:   'You have used 80% of today\'s allowance.',
        ));
      }
    }
  }

  // ── Locked-in spend accumulators ─────────────────────────
  // These are stamped at the moment of payment and never
  // reduced by deletions — only by explicitly un-marking paid.
  double _todaySpentAccum   = 0.0;
  String _todaySpentDate    = '';   // 'yyyy-M-d'
  double _monthlySpentAccum = 0.0;
  String _monthlySpentMonth = '';   // 'yyyy-M'

  double               get dailyAllowance       => _dailyAllowance;
  double               get savings              => _savings;
  double               get monthlyBudget        => _monthlyBudget;
  List<WalletExpense>  get expenses             => List.unmodifiable(_expenses);
  List<SavingsPoint>   get savingsHistory       => List.unmodifiable(_savingsHistory);
  List<SavingsEntry>   get savingsLog           => List.unmodifiable(_savingsLog);
  List<MonthlySpendPoint> get monthlySpendHistory =>
      List.unmodifiable(_monthlySpendHistory);

  // ── Monthly spend — locked in at payment time, unaffected by deletions ──
  double get monthlySpent {
    final now      = DateTime.now();
    final monthStr = '${now.year}-${now.month}';
    if (_monthlySpentMonth != monthStr) return 0.0;
    return _monthlySpentAccum;
  }

  // ── Budget progress bar (0.0–1.0, clamped) ───────────────
  double get budgetUsedFraction {
    if (_monthlyBudget <= 0) return 0.0;
    return (monthlySpent / _monthlyBudget).clamp(0.0, 1.0);
  }

  // ── TODAY's spend — locked in at payment time, unaffected by deletions ──
  double get todaySpent {
    final now      = DateTime.now();
    final todayStr = '${now.year}-${now.month}-${now.day}';
    if (_todaySpentDate != todayStr) return 0.0;
    return _todaySpentAccum;
  }

  // ── Daily remaining (can go negative if over-spent) ──────
  double get dailyRemaining => _dailyAllowance - todaySpent;
  bool get onboardingComplete => _onboardingComplete;
  double get originalAllowanceAmount => _originalAllowanceAmount;
  String get allowanceFrequency => _allowanceFrequency;
  Map<String, double> get categoryBudgets => Map.unmodifiable(_categoryBudgets);
  List<Map<String, dynamic>> get perDiemItems => List.unmodifiable(_perDiemItems);
  List<int> get schoolDays => List.unmodifiable(_schoolDays);
  double get perDiemDaily       => _perDiemDaily;
  double get academicsDaily     => _academicsDaily;
  double get discretionaryDaily => _discretionaryDaily;
  double get savingsDaily       => _savingsDaily;
  Map<String, double> get categoryBalances => Map.unmodifiable(_categoryBalances);
  double get academicsBalance     => _categoryBalances['academics']     ?? 0.0;
  double get discretionaryBalance => _categoryBalances['discretionary'] ?? 0.0;
  double get savingsBalance       => _categoryBalances['savings']       ?? 0.0;
  double get perDiemBalance       => _categoryBalances['perDiem']       ?? 0.0;

double get perDiemSpent => _expenses
    .where((e) => e.status == WalletExpenseStatus.paid && e.deductFrom.name == 'perDiem')
    .fold(0.0, (sum, e) => sum + e.amount);
double get academicsSpent => _expenses
    .where((e) => e.status == WalletExpenseStatus.paid && e.deductFrom.name == 'academics')
    .fold(0.0, (sum, e) => sum + e.amount);
double get discretionarySpent => _expenses
    .where((e) => e.status == WalletExpenseStatus.paid && e.deductFrom.name == 'discretionary')
    .fold(0.0, (sum, e) => sum + e.amount);
double get savingsSpent => _expenses
    .where((e) => e.status == WalletExpenseStatus.paid && e.deductFrom.name == 'savings')
    .fold(0.0, (sum, e) => sum + e.amount);
  // ─────────────────────────────────────────────────────────
  // Category-level aggregators
  // These power the Budget Allocation bar chart and the
  // High Priority Expenses donut / balance cards.
  // ─────────────────────────────────────────────────────────

  // Total amount of all ACTIVE (unpaid + overdue) expenses per category.
  // Use this for "what do I still owe" — e.g. high-priority balance cards.
  double totalForCategory(WalletExpenseCategory cat) {
    return _expenses
        .where((e) =>
            e.category == cat &&
            (e.status == WalletExpenseStatus.unpaid ||
             e.status == WalletExpenseStatus.overdue))
        .fold(0.0, (sum, e) => sum + e.amount);
  }

  // Total committed this month per category — ALL statuses.
  // Paid + unpaid + overdue = the full picture of what you've allocated.
  // This is what the Budget Allocation bar chart should show so that marking
  // an expense paid doesn't make its bar disappear.
  double committedThisMonthForCategory(WalletExpenseCategory cat) {
    final now = DateTime.now();
    return _expenses
        .where((e) =>
            e.category == cat)
        .where((e) {
          final ref = e.dueDate ?? DateTime.now();
          return ref.year == now.year && ref.month == now.month;
        })
        .fold(0.0, (sum, e) => sum + e.amount);
  }

  // Total PAID this month per category.
  double paidThisMonthForCategory(WalletExpenseCategory cat) {
    final now = DateTime.now();
    return _expenses
        .where((e) =>
            e.category == cat &&
            e.status == WalletExpenseStatus.paid)
        .where((e) {
          final ref = e.dueDate ?? DateTime.now();
          return ref.year == now.year && ref.month == now.month;
        })
        .fold(0.0, (sum, e) => sum + e.amount);
  }

  // All active expenses that are high priority (school + health).
  // Powers the High Priority donut chart.
  List<WalletExpense> get highPriorityExpenses => _expenses
      .where((e) =>
          e.category.isHighPriority &&
          (e.status == WalletExpenseStatus.unpaid ||
           e.status == WalletExpenseStatus.overdue))
      .toList();

  // Convenience: total owed per high-priority category.
  // Used by the Academics and Health balance cards.
  double remainingForCategory(WalletExpenseCategory cat) {
    // How much of the monthly budget is "available" for this category,
    // defined as: (paid this month in cat) subtracted from nothing —
    // we return the raw unpaid total since there's no per-category
    // sub-budget yet. Step 2 will add that.
    return totalForCategory(cat);
  }

  // ─────────────────────────────────────────────────────────
  // Initialisation
  // ─────────────────────────────────────────────────────────

  Future<void> load() async {
    if (!AuthStore.instance.isLoggedIn) return;
    final currentUserId = AuthStore.instance.userId;
    if (_loadedUserId == currentUserId) return;
    _loadedUserId = currentUserId;

    _dailyAllowance = 0.0;
    _savings        = 0.0;
    _monthlyBudget  = 0.0;
    _expenses.clear();
    _savingsHistory.clear();
    _monthlySpendHistory.clear();

    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = prefs.getString(_kWalletData);
      if (raw != null) {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        _dailyAllowance = (map['dailyAllowance'] as num?)?.toDouble() ?? 0.0;
        _savings        = (map['savings']        as num?)?.toDouble() ?? 0.0;
        _monthlyBudget  = (map['monthlyBudget']  as num?)?.toDouble() ?? 0.0;
        _todaySpentAccum   = (map['todaySpentAccum']   as num?)?.toDouble() ?? 0.0;
        _todaySpentDate    =  map['todaySpentDate']    as String? ?? '';
        _monthlySpentAccum = (map['monthlySpentAccum'] as num?)?.toDouble() ?? 0.0;
        _monthlySpentMonth =  map['monthlySpentMonth'] as String? ?? '';
        final list      = map['expenses'] as List? ?? [];
        _expenses.addAll(list.map(
            (e) => WalletExpense.fromJson(Map<String, dynamic>.from(e as Map))));
        final histList  = map['savingsHistory'] as List? ?? [];
        _savingsHistory.addAll(histList.map(
            (e) => SavingsPoint.fromJson(Map<String, dynamic>.from(e as Map))));
        final logList   = map['savingsLog'] as List? ?? [];
        _savingsLog.addAll(logList.map(
            (e) => SavingsEntry.fromJson(Map<String, dynamic>.from(e as Map))));
        final mspList   = map['monthlySpendHistory'] as List? ?? [];
        _monthlySpendHistory.addAll(mspList.map(
            (e) => MonthlySpendPoint.fromJson(Map<String, dynamic>.from(e as Map))));
            _onboardingComplete = (map['onboardingComplete'] as bool?) ?? false;
            _originalAllowanceAmount = (map['originalAllowanceAmount'] as num?)?.toDouble() ?? 0.0;
            _allowanceFrequency = (map['allowanceFrequency'] as String?) ?? 'daily';
            _perDiemItems = (map['perDiemItems'] as List? ?? [])
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
            _schoolDays = (map['schoolDays'] as List? ?? [])
                .map((e) => (e as num).toInt())
                .toList();
            _perDiemDaily       = (map['perDiemDaily']       as num?)?.toDouble() ?? 0.0;
            _academicsDaily     = (map['academicsDaily']      as num?)?.toDouble() ?? 0.0;
            _discretionaryDaily = (map['discretionaryDaily']  as num?)?.toDouble() ?? 0.0;
            _savingsDaily       = (map['savingsDaily']        as num?)?.toDouble() ?? 0.0;
            _lastAccumulationDate = map['lastAccumulationDate'] as String? ?? '';
            final catBalances = map['categoryBalances'] as Map<String, dynamic>? ?? {};
            _categoryBalances.clear();
            catBalances.forEach((k, v) {
              _categoryBalances[k] = (v as num).toDouble();
            });
        final catBudgets = map['categoryBudgets'] as Map<String, dynamic>? ?? {};
        _categoryBudgets.clear();
            catBudgets.forEach((k, v) {
          _categoryBudgets[k] = (v as num).toDouble();
        });
      }
    } catch (_) {
      _dailyAllowance = 0.0;
      _savings        = 0.0;
      _expenses.clear();
      _savingsHistory.clear();
      _savingsLog.clear();
      _monthlySpendHistory.clear();
      await prefs.remove(_kWalletData);
    }

 _recomputeOverdue();
  await runDailyAccumulation();
  notifyListeners();
  }
  // ─────────────────────────────────────────────────────────
  // Overdue recomputation
  // ─────────────────────────────────────────────────────────

  Future<void> recomputeOverdue() async {
    final changed = _recomputeOverdue();
    if (changed) {
      notifyListeners();
      await save();
    }
  }

  bool _recomputeOverdue() {
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    bool anyChanged = false;

    for (int i = 0; i < _expenses.length; i++) {
      final e = _expenses[i];

      if (e.status == WalletExpenseStatus.paid) continue;

      final due = e.dueDate;
      if (due == null) continue;

      final dueDate = DateTime(due.year, due.month, due.day);

      if (dueDate.isBefore(todayDate) &&
          e.status != WalletExpenseStatus.overdue) {
        _expenses[i] = e.copyWith(status: WalletExpenseStatus.overdue);
        anyChanged = true;
        _pushNotif(AppNotification(
          id:       'wallet_overdue_${e.id}_${dueDate.millisecondsSinceEpoch}',
          type:     NotificationType.walletExpenseOverdue,
          sourceId: e.id,
          title:    'Expense Overdue',
          subtitle: e.name,
          detail:   '₱${e.amount.toStringAsFixed(2)} was due ${dueDate.day}/${dueDate.month}/${dueDate.year}.',
        ));
      } else if (!dueDate.isBefore(todayDate) &&
          e.status == WalletExpenseStatus.overdue) {
        _expenses[i] = e.copyWith(status: WalletExpenseStatus.unpaid);
        anyChanged = true;
      }

      // Due-soon: due tomorrow and still unpaid/overdue.
      final tomorrow = todayDate.add(const Duration(days: 1));
      if (dueDate == tomorrow &&
          e.status != WalletExpenseStatus.paid) {
        _pushNotif(AppNotification(
          id:       'wallet_due_soon_${e.id}_${dueDate.millisecondsSinceEpoch}',
          type:     NotificationType.walletExpenseDueSoon,
          sourceId: e.id,
          title:    'Expense Due Tomorrow',
          subtitle: e.name,
          detail:   '₱${e.amount.toStringAsFixed(2)} is due tomorrow.',
        ));
      }
    }
    return anyChanged;
  }

  // ─────────────────────────────────────────────────────────
  // Persistence
  // ─────────────────────────────────────────────────────────

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kWalletData,
      jsonEncode({
        'dailyAllowance': _dailyAllowance,
        'savings':        _savings,
        'monthlyBudget':  _monthlyBudget,
        'todaySpentAccum':   _todaySpentAccum,
        'todaySpentDate':    _todaySpentDate,
        'monthlySpentAccum': _monthlySpentAccum,
        'monthlySpentMonth': _monthlySpentMonth,
        'expenses':             _expenses.map((e) => e.toJson()).toList(),
        'savingsHistory':       _savingsHistory.map((p) => p.toJson()).toList(),
        'savingsLog':           _savingsLog.map((e) => e.toJson()).toList(),
        'monthlySpendHistory':  _monthlySpendHistory.map((p) => p.toJson()).toList(),
        'onboardingComplete': _onboardingComplete,
        'originalAllowanceAmount': _originalAllowanceAmount,
        'allowanceFrequency': _allowanceFrequency,
        'categoryBudgets': _categoryBudgets,
        'perDiemItems':          _perDiemItems,
        'schoolDays':            _schoolDays,
        'perDiemDaily':          _perDiemDaily,
        'academicsDaily':        _academicsDaily,
        'discretionaryDaily':    _discretionaryDaily,
        'savingsDaily':          _savingsDaily,
        'categoryBalances':      _categoryBalances,
        'lastAccumulationDate':  _lastAccumulationDate,
      }),
    );
  }

  // ─────────────────────────────────────────────────────────
  // Reload / clear
  // ─────────────────────────────────────────────────────────

  Future<void> reload() async => load();

  // ─────────────────────────────────────────────────────────
  // Mutators
  // ─────────────────────────────────────────────────────────

  Future<void> setDailyAllowance(double value) async {
    _dailyAllowance = value;
    notifyListeners();
    await save();
  }

  Future<void> setSavings(double value) async {
    _savings = value;
    _appendSavingsSnapshot();
    notifyListeners();
    await save();
  }

  // Appends a savings snapshot for the current month.
  // Replaces any existing entry for the same month so there's at most one
  // point per month on the chart.
  void _appendSavingsSnapshot() {
    const monthLabels = [
      'Jan','Feb','Mar','Apr','May','Jun',
      'Jul','Aug','Sep','Oct','Nov','Dec',
    ];
    final now   = DateTime.now();
    final label = monthLabels[now.month - 1];
    // Replace existing point for the same month, otherwise append.
    final idx = _savingsHistory.indexWhere((p) => p.month == label);
    if (idx >= 0) {
      _savingsHistory[idx] = SavingsPoint(label, _savings);
    } else {
      _savingsHistory.add(SavingsPoint(label, _savings));
    }
  }

  // Snapshots the current month's spend + budget into history before the
  // accumulator is about to be reset (month rollover).  Replaces any existing
  // entry for the same label so there's at most one point per month.
  void _appendMonthlySpendSnapshot() {
    const monthLabels = [
      'Jan','Feb','Mar','Apr','May','Jun',
      'Jul','Aug','Sep','Oct','Nov','Dec',
    ];
    final now   = DateTime.now();
    final label = '${monthLabels[now.month - 1]} ${now.year.toString().substring(2)}';
    final idx   = _monthlySpendHistory.indexWhere((p) => p.month == label);
    final point = MonthlySpendPoint(label, _monthlySpentAccum, _monthlyBudget);
    if (idx >= 0) {
      _monthlySpendHistory[idx] = point;
    } else {
      _monthlySpendHistory.add(point);
      // Keep at most 12 months of history.
      if (_monthlySpendHistory.length > 12) _monthlySpendHistory.removeAt(0);
    }
  }

  // Manually record a savings snapshot (e.g. called at month-end).
  Future<void> recordSavingsSnapshot() async {
    _appendSavingsSnapshot();
    notifyListeners();
    await save();
  }

  Future<void> setMonthlyBudget(double value) async {
    _monthlyBudget = value;
    notifyListeners();
    await save();
  }

  Future<void> addExpense(WalletExpense expense) async {
    _expenses.add(expense);
    _pushNotif(AppNotification(
      id:       'wallet_added_${expense.id}',
      type:     NotificationType.walletExpenseAdded,
      sourceId: expense.id,
      title:    'New Expense Added',
      subtitle: expense.name,
      detail:   '₱${expense.amount.toStringAsFixed(2)} logged.',
    ));
    notifyListeners();
    await save();
  }

  Future<void> markExpensePaid(int index) async {
    if (index < 0 || index >= _expenses.length) return;
    final e = _expenses[index];
    final now = DateTime.now();
    _expenses[index] = e.copyWith(
      status: WalletExpenseStatus.paid,
      paidAt: now,
    );

    final todayStr = '${now.year}-${now.month}-${now.day}';
    final monthStr = '${now.year}-${now.month}';

    if (_todaySpentDate != todayStr) {
      _todaySpentAccum = 0.0;
      _todaySpentDate  = todayStr;
    }
    if (_monthlySpentMonth != monthStr) {
      _appendMonthlySpendSnapshot();
      _monthlySpentAccum = 0.0;
      _monthlySpentMonth = monthStr;
    }

    _todaySpentAccum   += e.amount;
    _monthlySpentAccum += e.amount;

    // Deduct from the appropriate balance
    if (e.deductFrom != DeductFrom.doNotDeduct) {
      final key = e.customBudgetKey ?? e.deductFrom.name;
      _categoryBalances[key] = (_categoryBalances[key] ?? 0.0) - e.amount;
    }

    _pushNotif(AppNotification(
      id:       'wallet_paid_${e.id}',
      type:     NotificationType.walletExpensePaid,
      sourceId: e.id,
      title:    'Expense Paid',
      subtitle: e.name,
      detail:   '₱${e.amount.toStringAsFixed(2)} marked as paid.',
    ));
    _checkBudgetAndDailyWarnings();

    notifyListeners();
    await save();
  }

  Future<void> toggleExpensePaidUnpaid(int index) async {
    if (index < 0 || index >= _expenses.length) return;
    final e = _expenses[index];
    WalletExpenseStatus next;

    if (e.status == WalletExpenseStatus.paid) {
      // Unpaying — revert to overdue or unpaid, and clear paidAt.
      final today = DateTime.now();
      final todayDate = DateTime(today.year, today.month, today.day);
      if (e.dueDate != null) {
        final dueDate = DateTime(e.dueDate!.year, e.dueDate!.month, e.dueDate!.day);
        next = dueDate.isBefore(todayDate)
            ? WalletExpenseStatus.overdue
            : WalletExpenseStatus.unpaid;
      } else {
        next = WalletExpenseStatus.unpaid;
      }
      _expenses[index] = e.copyWith(status: next, clearPaidAt: true);

      // Reverse the locked-in spend only if it was paid today/this month.
      final paidAt = e.paidAt;
      if (paidAt != null) {
        final now      = DateTime.now();
        final todayStr = '${now.year}-${now.month}-${now.day}';
        final monthStr = '${now.year}-${now.month}';
        final pDayStr  = '${paidAt.year}-${paidAt.month}-${paidAt.day}';
        final pMonStr  = '${paidAt.year}-${paidAt.month}';
        if (_todaySpentDate == todayStr && pDayStr == todayStr) {
          _todaySpentAccum = (_todaySpentAccum - e.amount).clamp(0.0, double.infinity);
        }
        if (_monthlySpentMonth == monthStr && pMonStr == monthStr) {
          _monthlySpentAccum = (_monthlySpentAccum - e.amount).clamp(0.0, double.infinity);
        }

        // Add back to the appropriate balance
        if (e.deductFrom != DeductFrom.doNotDeduct) {
          final key = e.customBudgetKey ?? e.deductFrom.name;
          _categoryBalances[key] = (_categoryBalances[key] ?? 0.0) + e.amount;
        }

        // Remove stale budget/daily warning notifs if accumulators now drop below thresholds.
        final budgetFraction = _monthlyBudget > 0 ? _monthlySpentAccum / _monthlyBudget : 0.0;
        if (budgetFraction < 1.0) {
          TaskStore.instance.removeNotificationById('wallet_budget_exceeded_$monthStr');
        }
        if (budgetFraction < 0.8) {
          TaskStore.instance.removeNotificationById('wallet_budget_warning_$monthStr');
        }
        final dailyFraction = _dailyAllowance > 0 ? _todaySpentAccum / _dailyAllowance : 0.0;
        if (dailyFraction <= 1.0) {
          TaskStore.instance.removeNotificationById('wallet_daily_exceeded_$todayStr');
        }
        if (dailyFraction < 0.8) {
          TaskStore.instance.removeNotificationById('wallet_daily_warning_$todayStr');
        }
      }
    } else {
      // Paying — stamp paidAt and lock in the spend.
      final now = DateTime.now();
      _expenses[index] = e.copyWith(
        status: WalletExpenseStatus.paid,
        paidAt: now,
      );

      final todayStr = '${now.year}-${now.month}-${now.day}';
      final monthStr = '${now.year}-${now.month}';

      // Reset accumulators if crossing into a new day or month.
      if (_todaySpentDate != todayStr) {
        _todaySpentAccum = 0.0;
        _todaySpentDate  = todayStr;
      }
      if (_monthlySpentMonth != monthStr) {
        _appendMonthlySpendSnapshot();
        _monthlySpentAccum = 0.0;
        _monthlySpentMonth = monthStr;
      }

     _todaySpentAccum   += e.amount;
      _monthlySpentAccum += e.amount;

      if (e.deductFrom != DeductFrom.doNotDeduct) {
        final key = e.customBudgetKey ?? e.deductFrom.name;
        _categoryBalances[key] = (_categoryBalances[key] ?? 0.0) - e.amount;
      }

      _pushNotif(AppNotification(
        id:       'wallet_paid_${e.id}',
        type:     NotificationType.walletExpensePaid,
        sourceId: e.id,
        title:    'Expense Paid',
        subtitle: e.name,
        detail:   '₱${e.amount.toStringAsFixed(2)} marked as paid.',
      ));
      _checkBudgetAndDailyWarnings();
    }

    notifyListeners();
    await save();
  }

  // ── Add directly to savings — replaces the old "deduct expense" flow ────
  Future<void> addToSavings(double amount, {String? note}) async {
    _savings += amount;
    _savingsLog.add(SavingsEntry(amount: amount, date: DateTime.now(), note: note));
    _appendSavingsSnapshot();
    notifyListeners();
    await save();
  }

  Future<void> removeExpense(int index) async {
    if (index < 0 || index >= _expenses.length) return;
    _expenses.removeAt(index);
    notifyListeners();
    await save();
  }

  /// Returns the index of the first expense whose [taskId] matches,
  /// or -1 if none found. Used by TaskStore to sync task completion → paid.
  int findExpenseIndexByTaskId(String taskId) =>
      _expenses.indexWhere((e) => e.taskId == taskId);

  /// Returns the index of the first expense whose [eventId] matches,
  /// or -1 if none found. Used by TaskStore to remove event-linked expenses.
  int findExpenseIndexByEventId(String eventId) =>
      _expenses.indexWhere((e) => e.eventId == eventId);

  Future<void> withdrawFromSavings(double amount, {String? note}) async {
    _savings = (_savings - amount).clamp(0.0, double.infinity);
    _savingsLog.add(SavingsEntry(
      amount: -amount,
      date: DateTime.now(),
      note: note ?? 'Withdrawal',
    ));
    _appendSavingsSnapshot();
    notifyListeners();
    await save();
  }

  Future<void> clearSavingsLog() async {
    _savingsLog.clear();
    notifyListeners();
    await save();
  }

  Future<void> clear() async {
    _dailyAllowance = 0.0;
    _savings        = 0.0;
    _monthlyBudget  = 0.0;
    _todaySpentAccum   = 0.0;
    _todaySpentDate    = '';
    _monthlySpentAccum = 0.0;
    _monthlySpentMonth = '';
    _expenses.clear();
    _savingsHistory.clear();
    _savingsLog.clear();
    _monthlySpendHistory.clear();
    _loadedUserId   = null;
    _onboardingComplete = false;
    _categoryBudgets.clear();
    _perDiemItems.clear();
    _schoolDays.clear();
    _perDiemDaily       = 0.0;
    _academicsDaily     = 0.0;
    _discretionaryDaily = 0.0;
    _savingsDaily       = 0.0;
    _categoryBalances.clear();
    _lastAccumulationDate = '';
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kWalletData);
    notifyListeners();
  }
Future<void> markOnboardingComplete({
  required double originalAmount,
  required String frequency,
}) async {
  _onboardingComplete      = true;
  _originalAllowanceAmount = originalAmount;
  _allowanceFrequency      = frequency;

  final schoolDaysCount = _schoolDays.isNotEmpty ? _schoolDays.length : 5;
  final monthly = frequency == 'daily'
      ? originalAmount * schoolDaysCount * 4
      : frequency == 'weekly'
          ? originalAmount * 4
          : originalAmount;
  _monthlyBudget = monthly;

  // Seed today's balances immediately so bars show data right away
  final now      = DateTime.now();
  final todayStr = '${now.year}-${now.month}-${now.day}';

  if (_schoolDays.contains(now.weekday)) {
    _categoryBalances['perDiem']       = (_categoryBalances['perDiem']       ?? 0.0) + _perDiemDaily;
    _categoryBalances['academics']     = (_categoryBalances['academics']     ?? 0.0) + _academicsDaily;
    _categoryBalances['discretionary'] = (_categoryBalances['discretionary'] ?? 0.0) + _discretionaryDaily;
    _categoryBalances['savings']       = (_categoryBalances['savings']       ?? 0.0) + _savingsDaily;
  }

  // Stamp today so runDailyAccumulation won't double-count
  _lastAccumulationDate = todayStr;

  notifyListeners();
  await save();
}

Future<void> setCategoryBudget(WalletExpenseCategory cat, double amount) async {
  _categoryBudgets[cat.name] = amount;
  notifyListeners();
  await save();
}

double getCategoryBudget(WalletExpenseCategory cat) =>
    _categoryBudgets[cat.name] ?? 0.0;
    Future<void> setPerDiemItems(List<Map<String, dynamic>> items) async {
  _perDiemItems = items;
  notifyListeners();
  await save();
}

Future<void> setSchoolDays(List<int> days) async {
  _schoolDays = days;
  notifyListeners();
  await save();
}

Future<void> setDailyBudgets({
  required double perDiemDaily,
  required double academicsDaily,
  required double discretionaryDaily,
  required double savingsDaily,
}) async {
  _perDiemDaily       = perDiemDaily;
  _academicsDaily     = academicsDaily;
  _discretionaryDaily = discretionaryDaily;
  _savingsDaily       = savingsDaily;
  notifyListeners();
  await save();
}

Future<void> setCategoryBalance(String key, double amount) async {
  _categoryBalances[key] = amount;
  notifyListeners();
  await save();
}

double getCategoryBalance(String key) => _categoryBalances[key] ?? 0.0;
Future<void> runDailyAccumulation() async {
  if (!_onboardingComplete) return;
  if (_schoolDays.isEmpty) return;

  final now     = DateTime.now();
  final todayStr = '${now.year}-${now.month}-${now.day}';
  if (_lastAccumulationDate == todayStr) return; // already ran today

  // Count missed school days since last accumulation
  DateTime cursor;
if (_lastAccumulationDate.isEmpty) {
    // First run after onboarding — start from today so we don't
    // accumulate phantom days before the user set up their budget.
    cursor = DateTime(now.year, now.month, now.day);
  } else {
    try {
      final parts = _lastAccumulationDate.split('-');
      cursor = DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]))
          .add(const Duration(days: 1));
    } catch (_) {
      cursor = DateTime(now.year, now.month, now.day);
    }
  }

  int missedDays = 0;
  while (!cursor.isAfter(now)) {
    if (_schoolDays.contains(cursor.weekday)) missedDays++;
    cursor = cursor.add(const Duration(days: 1));
  }

 if (missedDays > 0) {
    _categoryBalances['perDiem'] =
        (_categoryBalances['perDiem'] ?? 0.0) + (_perDiemDaily * missedDays);
    _categoryBalances['academics'] =
        (_categoryBalances['academics'] ?? 0.0) + (_academicsDaily * missedDays);
    _categoryBalances['discretionary'] =
        (_categoryBalances['discretionary'] ?? 0.0) + (_discretionaryDaily * missedDays);
    _categoryBalances['savings'] =
        (_categoryBalances['savings'] ?? 0.0) + (_savingsDaily * missedDays);

    // Also accumulate savings store so the Savings card reflects reality
    _savings += (_savingsDaily * missedDays);
  }

  _lastAccumulationDate = todayStr;
  notifyListeners();
  await save();
}

}