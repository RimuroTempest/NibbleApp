import 'dart:convert';
import 'dart:math' as math;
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
List<Map<String, dynamic>> _customCategories = [];
List<Map<String, dynamic>> _perDiemItems = [];
List<int> _schoolDays = [];
double _perDiemDaily       = 0.0;
double _academicsDaily     = 0.0;
double _discretionaryDaily = 0.0;
double _savingsDaily       = 0.0;
final Map<String, double> _categoryBalances = {};
String _lastAccumulationDate = '';
/// When true, initial accrual for all budget buckets counts school days from the
/// 1st of the current calendar month through today; when false, from [budgetAnchorDate].
bool _categoryAccrualFromMonthStart = false;
/// First calendar day wallet budget accrual applies (set at onboarding completion).
String _budgetAnchorDate = '';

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
bool get categoryAccrualFromMonthStart => _categoryAccrualFromMonthStart;
String get budgetAnchorDate => _budgetAnchorDate;
Map<String, double> get categoryBalances {
  final m = <String, double>{
    'perDiem': getCategoryBalance('perDiem'),
    'academics': getCategoryBalance('academics'),
    'discretionary': getCategoryBalance('discretionary'),
    'savings': getCategoryBalance('savings'),
  };
  for (final c in _customCategories) {
    final k = c['key'] as String? ?? '';
    if (k.isNotEmpty) m[k] = getCategoryBalance(k);
  }
  return Map.unmodifiable(m);
}
double get academicsBalance => getCategoryBalance('academics');
double get discretionaryBalance => getCategoryBalance('discretionary');
double get savingsBalance => getCategoryBalance('savings');
double get perDiemBalance => getCategoryBalance('perDiem');
List<Map<String, dynamic>> get customCategories => List.unmodifiable(_customCategories);

double get perDiemSpent => _expenses
  .where((e) =>
      e.status == WalletExpenseStatus.paid &&
      e.deductFrom == DeductFrom.perDiem)
  .fold(0.0, (sum, e) => sum + e.amount);

/// Treats the per-diem daily rate as consumed for each accrual day (routine spend).
double get perDiemImplicitConsumed {
  if (!_onboardingComplete || _perDiemDaily <= 0) return 0.0;
  final now = DateTime.now();
  final d = budgetAccrualDaysThrough(
      DateTime(now.year, now.month, now.day));
  return _perDiemDaily * d;
}
double get academicsSpent => _expenses
  .where((e) =>
      e.status == WalletExpenseStatus.paid &&
      e.deductFrom == DeductFrom.academics)
  .fold(0.0, (sum, e) => sum + e.amount);
double get discretionarySpent => _expenses
  .where((e) =>
      e.status == WalletExpenseStatus.paid &&
      e.deductFrom == DeductFrom.discretionary)
  .fold(0.0, (sum, e) => sum + e.amount);
double get savingsSpent => _expenses
  .where((e) =>
      e.status == WalletExpenseStatus.paid &&
      e.deductFrom == DeductFrom.savings)
  .fold(0.0, (sum, e) => sum + e.amount);

/// Paid spend against a user-defined budget bucket (matches [markExpensePaid] keys).
double customCategorySpent(String customKey) => _expenses
    .where((e) =>
        e.status == WalletExpenseStatus.paid && e.customBudgetKey == customKey)
    .fold(0.0, (sum, e) => sum + e.amount);

bool _expenseReferencesBuiltIn(DeductFrom d) => _expenses.any((e) =>
    e.customBudgetKey == null && e.deductFrom == d);

bool _expenseReferencesCustomKey(String key) =>
    _expenses.any((e) => e.customBudgetKey == key);

int _calendarDaysInclusive(DateTime start, DateTime end) {
  final s = DateTime(start.year, start.month, start.day);
  final e = DateTime(end.year, end.month, end.day);
  if (e.isBefore(s)) return 0;
  return e.difference(s).inDays + 1;
}

/// Calendar days from accrual start (month 1st vs [budgetAnchorDate]) through [end] (inclusive).
int budgetAccrualDaysThrough(DateTime end) {
  final e = DateTime(end.year, end.month, end.day);
  final DateTime start;
  if (_categoryAccrualFromMonthStart) {
    start = DateTime(e.year, e.month, 1);
  } else {
    final anchor = _parseBudgetAnchorDate();
    start = anchor ?? e;
  }
  return _calendarDaysInclusive(start, e);
}

/// Calendar days from accrual start through the last day of [ref]'s month.
int budgetAccrualDaysThroughEndOfMonth(DateTime ref) {
  final last = DateTime(ref.year, ref.month + 1, 0);
  return budgetAccrualDaysThrough(last);
}

/// Remaining in a built-in bucket: (daily × accrual days) − paid spend from that bucket.
double _builtInRemainingFromAllocations(DeductFrom d) {
  if (!_onboardingComplete) return 0.0;
  final now = DateTime.now();
  final dayCount =
      budgetAccrualDaysThrough(DateTime(now.year, now.month, now.day));
  switch (d) {
    case DeductFrom.perDiem:
      return _perDiemDaily * dayCount - perDiemSpent;
    case DeductFrom.academics:
      return _academicsDaily * dayCount - academicsSpent;
    case DeductFrom.discretionary:
      return _discretionaryDaily * dayCount - discretionarySpent;
    case DeductFrom.savings:
      return _savings.clamp(0.0, double.infinity);
    case DeductFrom.doNotDeduct:
      return 0.0;
  }
}

/// Syncs persisted map for UI that still reads raw balances (custom editor).
void _syncBuiltInCategoryBalancesFromAllocations() {
  for (final d in [
    DeductFrom.perDiem,
    DeductFrom.academics,
    DeductFrom.discretionary,
  ]) {
    final key = d.name;
    final r = _builtInRemainingFromAllocations(d);
    _categoryBalances[key] = math.max(0.0, r);
  }
  _categoryBalances['savings'] = _savings.clamp(0.0, double.infinity);
  for (final cat in _customCategories) {
    final key = cat['key'] as String? ?? '';
    if (key.isEmpty) continue;
    final daily = (cat['dailyAmount'] as num?)?.toDouble() ?? 0.0;
    final now = DateTime.now();
    final d = budgetAccrualDaysThrough(DateTime(now.year, now.month, now.day));
    _categoryBalances[key] =
        math.max(0.0, daily * d - customCategorySpent(key));
  }
}

/// Returns only DeductFrom options that have a positive daily budget allocated.
List<DeductFrom> get availableDeductFromOptions {
  final options = <DeductFrom>[];
  if (_perDiemDaily > 0) options.add(DeductFrom.perDiem);
  if (_academicsDaily > 0) options.add(DeductFrom.academics);
  if (_discretionaryDaily > 0) options.add(DeductFrom.discretionary);
  if (_savingsDaily > 0) options.add(DeductFrom.savings);
  options.add(DeductFrom.doNotDeduct);
  return options;
}

/// Returns only custom categories that have a positive daily budget allocated.
List<Map<String, dynamic>> get availableCustomCategories {
  return _customCategories.where((cat) {
    final dailyAmount = (cat['dailyAmount'] as num?)?.toDouble() ?? 0.0;
    return dailyAmount > 0;
  }).toList();
}

bool _includeBuiltInPicker(DeductFrom d, double daily) =>
    daily > 0 || _expenseReferencesBuiltIn(d);

bool _includeCustomPicker(String key, double daily) =>
    daily > 0 || _expenseReferencesCustomKey(key);

/// Every “deduct from” target: active buckets, buckets still referenced by expenses, and Others.
List<Map<String, dynamic>> get deductFromPickerCategories {
  final result = <Map<String, dynamic>>[];
  if (_includeBuiltInPicker(DeductFrom.perDiem, _perDiemDaily)) {
    result.add({
      'type': 'built-in',
      'deductFrom': DeductFrom.perDiem,
      'name': 'Per Diem',
      'dailyAmount': _perDiemDaily,
    });
  }
  if (_includeBuiltInPicker(DeductFrom.academics, _academicsDaily)) {
    result.add({
      'type': 'built-in',
      'deductFrom': DeductFrom.academics,
      'name': 'Academics',
      'dailyAmount': _academicsDaily,
    });
  }
  if (_includeBuiltInPicker(DeductFrom.discretionary, _discretionaryDaily)) {
    result.add({
      'type': 'built-in',
      'deductFrom': DeductFrom.discretionary,
      'name': 'Discretionary',
      'dailyAmount': _discretionaryDaily,
    });
  }
  if (_includeBuiltInPicker(DeductFrom.savings, _savingsDaily)) {
    result.add({
      'type': 'built-in',
      'deductFrom': DeductFrom.savings,
      'name': 'Savings',
      'dailyAmount': _savingsDaily,
    });
  }
  for (final cat in _customCategories) {
    final key = cat['key'] as String? ?? '';
    if (key.isEmpty) continue;
    final dailyAmount = (cat['dailyAmount'] as num?)?.toDouble() ?? 0.0;
    if (!_includeCustomPicker(key, dailyAmount)) continue;
    result.add({
      'type': 'custom',
      'key': key,
      'name': cat['name'] as String? ?? 'Custom',
      'dailyAmount': dailyAmount,
      'colorValue': cat['colorValue'] as int? ?? 0xFF9B88E8,
      'iconCode': cat['iconCode'] as int? ?? 0xe187,
    });
  }
  result.add({
    'type': 'built-in',
    'deductFrom': DeductFrom.doNotDeduct,
    'name': 'Others',
    'dailyAmount': 0.0,
  });
  return result;
}

/// Built-in + custom buckets with a daily rate (for flows that only need funded lines).
List<Map<String, dynamic>> get availableBudgetCategories {
  final result = <Map<String, dynamic>>[];
  if (_perDiemDaily > 0) {
    result.add({
      'type': 'built-in',
      'deductFrom': DeductFrom.perDiem,
      'name': 'Per Diem',
      'dailyAmount': _perDiemDaily,
    });
  }
  if (_academicsDaily > 0) {
    result.add({
      'type': 'built-in',
      'deductFrom': DeductFrom.academics,
      'name': 'Academics',
      'dailyAmount': _academicsDaily,
    });
  }
  if (_discretionaryDaily > 0) {
    result.add({
      'type': 'built-in',
      'deductFrom': DeductFrom.discretionary,
      'name': 'Discretionary',
      'dailyAmount': _discretionaryDaily,
    });
  }
  if (_savingsDaily > 0) {
    result.add({
      'type': 'built-in',
      'deductFrom': DeductFrom.savings,
      'name': 'Savings',
      'dailyAmount': _savingsDaily,
    });
  }
  for (final cat in _customCategories) {
    final dailyAmount = (cat['dailyAmount'] as num?)?.toDouble() ?? 0.0;
    if (dailyAmount <= 0) continue;
    result.add({
      'type': 'custom',
      'key': cat['key'] as String,
      'name': cat['name'] as String? ?? 'Custom',
      'dailyAmount': dailyAmount,
      'colorValue': cat['colorValue'] as int? ?? 0xFF9B88E8,
      'iconCode': cat['iconCode'] as int? ?? 0xe187,
    });
  }
  return result;
}

/// Budget buckets for linking a cost (tasks, events). Built-ins use the same
/// remaining rule as wallet Category Balances. Custom buckets use the same formula.
List<Map<String, dynamic>> get budgetCategoriesWithPositiveBalance {
  final result = <Map<String, dynamic>>[];

  void addBuiltIn(DeductFrom d, String name, double daily) {
    if (_builtInRemainingFromAllocations(d) <= 0) return;
    result.add({
      'type': 'built-in',
      'deductFrom': d,
      'name': name,
      'dailyAmount': daily,
    });
  }

  addBuiltIn(DeductFrom.perDiem, 'Per Diem', _perDiemDaily);
  addBuiltIn(DeductFrom.academics, 'Academics', _academicsDaily);
  addBuiltIn(DeductFrom.discretionary, 'Discretionary', _discretionaryDaily);
  addBuiltIn(DeductFrom.savings, 'Savings', _savingsDaily);

  for (final cat in _customCategories) {
    final key = cat['key'] as String;
    final dailyAmount = (cat['dailyAmount'] as num?)?.toDouble() ?? 0.0;
    final now = DateTime.now();
    final d = budgetAccrualDaysThrough(DateTime(now.year, now.month, now.day));
    if (math.max(0.0, dailyAmount * d - customCategorySpent(key)) <= 0) {
      continue;
    }
    result.add({
      'type': 'custom',
      'key': key,
      'name': cat['name'] as String? ?? 'Custom',
      'dailyAmount': dailyAmount,
      'colorValue': cat['colorValue'] as int? ?? 0xFF9B88E8,
      'iconCode': cat['iconCode'] as int? ?? 0xe187,
    });
  }

  return result;
}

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

// All active expenses that are high priority (bills + transportation).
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
  _customCategories.clear();
  _categoryAccrualFromMonthStart = false;
  _budgetAnchorDate = '';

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
          _categoryAccrualFromMonthStart =
              (map['categoryAccrualFromMonthStart'] as bool?) ?? false;
          _budgetAnchorDate = map['budgetAnchorDate'] as String? ?? '';
          _customCategories = (map['customCategories'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          if (_onboardingComplete &&
              _budgetAnchorDate.isEmpty &&
              _lastAccumulationDate.isNotEmpty) {
            _budgetAnchorDate = _lastAccumulationDate;
          }
          if (_onboardingComplete &&
              _budgetAnchorDate.isEmpty) {
            final n = DateTime.now();
            _budgetAnchorDate = '${n.year}-${n.month}-${n.day}';
          }
          if (!_onboardingComplete) {
            _budgetAnchorDate = '';
          }
          if (_customCategories.isNotEmpty &&
              !(map.containsKey('categoryAccrualFromMonthStart'))) {
            final anyMonth = _customCategories
                .any((c) => c['startFromMonthStart'] == true);
            _categoryAccrualFromMonthStart = anyMonth;
          }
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
    _customCategories.clear();
    _categoryAccrualFromMonthStart = false;
    _budgetAnchorDate = '';
    await prefs.remove(_kWalletData);
  }

 _recomputeOverdue();
await runDailyAccumulation();
_syncBuiltInCategoryBalancesFromAllocations();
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
      'customCategories':      _customCategories,
      'categoryAccrualFromMonthStart': _categoryAccrualFromMonthStart,
      'budgetAnchorDate':      _budgetAnchorDate,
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
  _syncBuiltInCategoryBalancesFromAllocations();
  notifyListeners();
  await save();
}

Future<void> setAcademicsDaily(double value) async {
  _academicsDaily = value;
  _syncBuiltInCategoryBalancesFromAllocations();
  notifyListeners();
  await save();
}

Future<void> setDiscretionaryDaily(double value) async {
  _discretionaryDaily = value;
  _syncBuiltInCategoryBalancesFromAllocations();
  notifyListeners();
  await save();
}

Future<void> setSavingsDaily(double value) async {
  _savingsDaily = value;
  _syncBuiltInCategoryBalancesFromAllocations();
  notifyListeners();
  await save();
}

Future<void> setCustomCategories(List<Map<String, dynamic>> cats) async {
  _customCategories = cats;
  _syncBuiltInCategoryBalancesFromAllocations();
  notifyListeners();
  await save();
}

Future<void> addCustomCategory(Map<String, dynamic> cat) async {
  _customCategories.add(cat);
  _syncBuiltInCategoryBalancesFromAllocations();
  notifyListeners();
  await save();
}

Future<void> updateCustomCategory(int index, Map<String, dynamic> cat) async {
  if (index < 0 || index >= _customCategories.length) return;
  _customCategories[index] = cat;
  _syncBuiltInCategoryBalancesFromAllocations();
  notifyListeners();
  await save();
}

Future<void> removeCustomCategory(int index) async {
  if (index < 0 || index >= _customCategories.length) return;
  final key = _customCategories[index]['key'] as String;
  _customCategories.removeAt(index);
  _categoryBalances.remove(key);
  _syncBuiltInCategoryBalancesFromAllocations();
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
  _syncBuiltInCategoryBalancesFromAllocations();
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

  if (e.deductFrom == DeductFrom.savings) {
    _savings = (_savings - e.amount).clamp(0.0, double.infinity);
    _appendSavingsSnapshot();
  }
  _syncBuiltInCategoryBalancesFromAllocations();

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

      // Restore savings pool when reversing a savings-backed payment.
      if (e.deductFrom == DeductFrom.savings) {
        _savings += e.amount;
        _appendSavingsSnapshot();
      }
      _syncBuiltInCategoryBalancesFromAllocations();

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

    if (e.deductFrom == DeductFrom.savings) {
      _savings = (_savings - e.amount).clamp(0.0, double.infinity);
      _appendSavingsSnapshot();
    }
    _syncBuiltInCategoryBalancesFromAllocations();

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
  _syncBuiltInCategoryBalancesFromAllocations();
  notifyListeners();
  await save();
}

Future<void> removeExpense(int index) async {
  if (index < 0 || index >= _expenses.length) return;
  _expenses.removeAt(index);
  _syncBuiltInCategoryBalancesFromAllocations();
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
  _syncBuiltInCategoryBalancesFromAllocations();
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
  _customCategories.clear();
  _categoryAccrualFromMonthStart = false;
  _budgetAnchorDate = '';
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove(_kWalletData);
  notifyListeners();
}
Future<void> markOnboardingComplete({
required double originalAmount,
required String frequency,
required bool categoryAccrualFromMonthStart,
}) async {
_onboardingComplete      = true;
_originalAllowanceAmount = originalAmount;
_allowanceFrequency      = frequency;
_categoryAccrualFromMonthStart = categoryAccrualFromMonthStart;

final schoolDaysCount = _schoolDays.isNotEmpty ? _schoolDays.length : 5;
final monthly = frequency == 'daily'
    ? originalAmount * schoolDaysCount * 4
    : frequency == 'weekly'
        ? originalAmount * 4
        : originalAmount;
_monthlyBudget = monthly;

final now      = DateTime.now();
final todayStr = '${now.year}-${now.month}-${now.day}';
_budgetAnchorDate = todayStr;

final days = budgetAccrualDaysThrough(now);

_savings += _savingsDaily * days;

_lastAccumulationDate = todayStr;

_syncBuiltInCategoryBalancesFromAllocations();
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
_syncBuiltInCategoryBalancesFromAllocations();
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
_syncBuiltInCategoryBalancesFromAllocations();
notifyListeners();
await save();
}

DateTime? _parseBudgetAnchorDate() {
  if (_budgetAnchorDate.isEmpty) return null;
  try {
    final p = _budgetAnchorDate.split('-');
    return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  } catch (_) {
    return null;
  }
}

Future<void> setCategoryAccrualFromMonthStart(bool value) async {
  _categoryAccrualFromMonthStart = value;
  _syncBuiltInCategoryBalancesFromAllocations();
  notifyListeners();
  await save();
}

Future<void> setCategoryBalance(String key, double amount) async {
  _categoryBalances[key] = amount;
  notifyListeners();
  await save();
}

double getCategoryBalance(String key) {
  if (!_onboardingComplete) return 0.0;
  final now = DateTime.now();
  final d = budgetAccrualDaysThrough(DateTime(now.year, now.month, now.day));
  switch (key) {
    case 'savings':
      return math.max(0.0, _savings);
    case 'perDiem':
      return math.max(0.0, _perDiemDaily * d - perDiemSpent);
    case 'academics':
      return math.max(0.0, _academicsDaily * d - academicsSpent);
    case 'discretionary':
      return math.max(0.0, _discretionaryDaily * d - discretionarySpent);
    default:
      for (final c in _customCategories) {
        if (c['key'] == key) {
          final daily = (c['dailyAmount'] as num?)?.toDouble() ?? 0.0;
          return math.max(0.0, daily * d - customCategorySpent(key));
        }
      }
      return 0.0;
  }
}

Future<void> runDailyAccumulation() async {
  if (!_onboardingComplete) return;

  final now = DateTime.now();
  final todayStr = '${now.year}-${now.month}-${now.day}';
  if (_lastAccumulationDate == todayStr) return;

  DateTime cursor;
  if (_lastAccumulationDate.isEmpty) {
    _lastAccumulationDate = todayStr;
    _syncBuiltInCategoryBalancesFromAllocations();
    notifyListeners();
    await save();
    return;
  } else {
    try {
      final parts = _lastAccumulationDate.split('-');
      cursor = DateTime(
              int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]))
          .add(const Duration(days: 1));
    } catch (_) {
      cursor = DateTime(now.year, now.month, now.day);
    }
  }

  var missedCalendarDays = 0;
  while (!cursor.isAfter(now)) {
    missedCalendarDays++;
    cursor = cursor.add(const Duration(days: 1));
  }

  if (missedCalendarDays > 0) {
    _savings += _savingsDaily * missedCalendarDays;
    _appendSavingsSnapshot();
  }

  _lastAccumulationDate = todayStr;
  _syncBuiltInCategoryBalancesFromAllocations();
  notifyListeners();
  await save();
}

}