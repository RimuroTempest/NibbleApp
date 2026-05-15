import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../constants/app_colors.dart';
import '../store/wallet_store.dart';
import '../store/class_schedule_store.dart';
import '../models/class_schedule.dart';
import '../main.dart';

// ─────────────────────────────────────────────────────────────
// WalletOnboardingScreen — 3-step wizard
//
// Step 1 — Class Schedule  (days + subjects per day + notify time)
// Step 2 — Allowance       (frequency + amount → daily rate)
// Step 3 — Budget Split    (Per Diem, Academics, Discretionary, Savings)
// ─────────────────────────────────────────────────────────────

class _Subject {
  String name;
  TimeOfDay time;
  int notifyMinutes;
  _Subject({required this.name, required this.time, this.notifyMinutes = 15});
}

class WalletOnboardingScreen extends StatefulWidget {
  const WalletOnboardingScreen({super.key});

  @override
  State<WalletOnboardingScreen> createState() => _WalletOnboardingScreenState();
}

class _WalletOnboardingScreenState extends State<WalletOnboardingScreen>
    with TickerProviderStateMixin {
  int _step = 0;
  late final PageController _pageController;

  // ── Step 1 ────────────────────────────────────────────────
  final Map<int, bool> _activeDays = {0: false, 1: false, 2: false, 3: false, 4: false, 5: false, 6: false};
  final Map<int, List<_Subject>> _subjects = {0: [], 1: [], 2: [], 3: [], 4: [], 5: [], 6: []};

  // ── Step 2 ────────────────────────────────────────────────
  int _allowanceFreq = 0;
  final TextEditingController _allowanceCtrl = TextEditingController();

  // ── FIX: _schoolDays count computed from _activeDays directly ──
  // Never use a store value here — it hasn't been saved yet during onboarding.
 int get _selectedSchoolDayCount =>
      _activeDays.values.where((v) => v).length.clamp(1, 7);

  double get _dailyRate {
    final raw = double.tryParse(_allowanceCtrl.text.trim()) ?? 0.0;
    if (raw <= 0) return 0.0;
    switch (_allowanceFreq) {
      case 0: // daily — amount IS the daily rate
        return raw;
      case 1: // weekly — divide by number of selected school days per week
        return raw / _selectedSchoolDayCount;
      case 2: // monthly — divide by school days per week × 4 weeks
        return raw / (_selectedSchoolDayCount * 4);
      default:
        return raw;
    }
  }

  // ── Step 3 ────────────────────────────────────────────────
  final List<Map<String, dynamic>> _perDiemItems = [
    {'name': 'Food',      'icon': Icons.restaurant_rounded,    'color': const Color(0xFFE8A870), 'ctrl': TextEditingController(), 'isPct': false},
    {'name': 'Transport', 'icon': Icons.directions_bus_rounded, 'color': const Color(0xFF4A90D9), 'ctrl': TextEditingController(), 'isPct': false},
  ];

  final TextEditingController _academicsCtrl     = TextEditingController();
  final TextEditingController _discretionaryCtrl = TextEditingController();
  final TextEditingController _savingsCtrl       = TextEditingController();

  bool _academicsEnabled     = false;
  bool _academicsIsPct       = false;
  bool _discretionaryEnabled = false;
  bool _discretionaryIsPct   = false;
  bool _savingsEnabled       = true;
  bool _savingsIsPct         = false;
  bool _savingsManual        = false;
  /// Applies to Per Diem, Academics, Discretionary, Savings, and all custom buckets.
  bool _categoryAccrualFromMonthStart = false;

  // ── Custom categories ─────────────────────────────────────
  final List<Map<String, dynamic>> _customCats = [];

  double _resolveVal(TextEditingController ctrl, bool isPct) {
    final v = double.tryParse(ctrl.text.trim()) ?? 0.0;
    return isPct ? _dailyRate * v / 100 : v;
  }

  double get _perDiemTotal => _perDiemItems.fold(0.0, (s, item) {
    final v = double.tryParse((item['ctrl'] as TextEditingController).text.trim()) ?? 0.0;
    return s + ((item['isPct'] as bool) ? _dailyRate * v / 100 : v);
  });

  double get _academicsAmt     => _academicsEnabled     ? _resolveVal(_academicsCtrl,     _academicsIsPct)     : 0.0;
  double get _discretionaryAmt => _discretionaryEnabled ? _resolveVal(_discretionaryCtrl, _discretionaryIsPct) : 0.0;
  double get _customCatsDailyTotal => _customCats.fold<double>(
        0.0,
        (sum, c) => sum + ((c['dailyAmount'] as num?)?.toDouble() ?? 0.0),
      );
  double get _savingsRemainder => (_dailyRate -
          _perDiemTotal -
          _academicsAmt -
          _discretionaryAmt -
          _customCatsDailyTotal)
      .clamp(0.0, double.infinity);
  double get _savingsAmt       => !_savingsEnabled ? 0.0 : _savingsManual ? _resolveVal(_savingsCtrl, _savingsIsPct) : _savingsRemainder;
  double get _totalAllocated   =>
      _perDiemTotal + _academicsAmt + _discretionaryAmt + _customCatsDailyTotal + _savingsAmt;

  // ── Animation ─────────────────────────────────────────────
  late final AnimationController _fadeCtrl;
  late final Animation<double>   _fadeAnim;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _fadeCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeIn);
    _fadeCtrl.forward();
    void rebuild() { if (mounted) setState(() {}); }
    _allowanceCtrl.addListener(rebuild);
    for (final item in _perDiemItems) (item['ctrl'] as TextEditingController).addListener(rebuild);
    _academicsCtrl.addListener(rebuild);
    _discretionaryCtrl.addListener(rebuild);
    _savingsCtrl.addListener(rebuild);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _allowanceCtrl.dispose();
    _fadeCtrl.dispose();
    for (final item in _perDiemItems) (item['ctrl'] as TextEditingController).dispose();
    _academicsCtrl.dispose();
    _discretionaryCtrl.dispose();
    _savingsCtrl.dispose();
    super.dispose();
  }

  void _next() {
    if (_step == 0 && !_activeDays.values.any((v) => v)) {
      _showSnack('Please select at least one school day.'); return;
    }
    if (_step == 1 && (double.tryParse(_allowanceCtrl.text.trim()) ?? 0) <= 0) {
      _showSnack('Please enter a valid allowance amount.'); return;
    }
    if (_step < 2) {
      setState(() => _step++);
      _pageController.animateToPage(_step, duration: const Duration(milliseconds: 350), curve: Curves.easeInOut);
    } else {
      _finish();
    }
  }

  void _back() {
    if (_step > 0) {
      setState(() => _step--);
      _pageController.animateToPage(_step, duration: const Duration(milliseconds: 350), curve: Curves.easeInOut);
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: GoogleFonts.poppins(fontSize: 13, color: AppColors.bg)),
      backgroundColor: AppColors.accent,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }

  Future<void> _finish() async {
    // ── Step 1: Save class schedules ──────────────────────
    for (final entry in _activeDays.entries) {
      if (!entry.value) continue;
      final weekday = entry.key + 1;
      for (final sub in _subjects[entry.key]!) {
        if (sub.name.trim().isEmpty) continue;
        await ClassScheduleStore.instance.add(ClassSchedule(
          id: '${DateTime.now().millisecondsSinceEpoch}_${sub.name}',
          name: sub.name.trim(),
          days: [weekday],
          time: sub.time,
          reminderMinutes: sub.notifyMinutes,
        ));
      }
    }

    final schoolDays = _activeDays.entries
        .where((e) => e.value)
        .map((e) => e.key + 1)
        .toList();

    // ── Step 2: Set school days & daily allowance FIRST ───
    // School days must be persisted before markOnboardingComplete
    // so that runDailyAccumulation uses the correct weekday list.
    await WalletStore.instance.setSchoolDays(schoolDays);
    await WalletStore.instance.setDailyAllowance(_dailyRate);

    // ── Step 3: Persist per-diem items ────────────────────
    final perDiemData = <Map<String, dynamic>>[];
    for (final item in _perDiemItems) {
      final val = double.tryParse(
              (item['ctrl'] as TextEditingController).text.trim()) ??
          0.0;
      if (val > 0) {
        perDiemData.add({
          'name': item['name'],
          'value': val,
          'isPct': item['isPct'],
        });
      }
    }
    await WalletStore.instance.setPerDiemItems(perDiemData);

    // ── Step 4: Set daily budget splits BEFORE markOnboardingComplete ──
    // markOnboardingComplete calls runDailyAccumulation which reads
    // these daily rates — they must be saved first or accumulation
    // will multiply 0 × days and write zeros to categoryBalances.
    // Save custom categories
    final customCatsData = _customCats.map((c) => {
      'key':                c['key'],
      'name':               c['name'],
      'iconCode':           (c['icon'] as IconData).codePoint,
      'colorValue':         (c['color'] as Color).value,
      'dailyAmount':        c['dailyAmount'],
    }).toList();
    await WalletStore.instance.setCustomCategories(customCatsData);

    await WalletStore.instance.setDailyBudgets(
      perDiemDaily:       _perDiemTotal,
      academicsDaily:     _academicsEnabled ? _academicsAmt     : 0,
      discretionaryDaily: _discretionaryEnabled ? _discretionaryAmt : 0,
      savingsDaily:       _savingsEnabled ? _savingsAmt         : 0,
    );

    // ── Step 5: Mark onboarding complete — seeds all category balances ──
    await WalletStore.instance.markOnboardingComplete(
      originalAmount: double.tryParse(_allowanceCtrl.text.trim()) ?? 0.0,
      frequency: ['daily', 'weekly', 'monthly'][_allowanceFreq],
      categoryAccrualFromMonthStart: _categoryAccrualFromMonthStart,
    );

    await ClassScheduleStore.instance.reload();

    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const MainScaffold()),
          (route) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                child: _ProgressHeader(step: _step),
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _Step1Schedule(
                      activeDays: _activeDays,
                      subjects: _subjects,
                      onDayToggled: (i, v) => setState(() => _activeDays[i] = v),
                      onSubjectsChanged: () => setState(() {}),
                    ),
                    _Step2Allowance(
                      freqIndex: _allowanceFreq,
                      controller: _allowanceCtrl,
                      dailyRate: _dailyRate,
                      onFreqChanged: (i) => setState(() => _allowanceFreq = i),
                    ),
                    _Step3Budget(
                      dailyRate: _dailyRate,
                      categoryAccrualFromMonthStart: _categoryAccrualFromMonthStart,
                      onCategoryAccrualFromMonthStart: (v) =>
                          setState(() => _categoryAccrualFromMonthStart = v),
                      perDiemItems: _perDiemItems,
                      academicsCtrl: _academicsCtrl,
                      academicsIsPct: _academicsIsPct,
                      academicsEnabled: _academicsEnabled,
                      discretionaryCtrl: _discretionaryCtrl,
                      discretionaryIsPct: _discretionaryIsPct,
                      discretionaryEnabled: _discretionaryEnabled,
                      savingsEnabled: _savingsEnabled,
                      savingsCtrl: _savingsCtrl,
                      savingsIsPct: _savingsIsPct,
                      savingsManual: _savingsManual,
                      savingsRemainder: _savingsRemainder,
                      totalAllocated: _totalAllocated,
                      customCats: _customCats,
                      onPerDiemChanged: () => setState(() {}),
                      onAddPerDiem: () => setState(() {
                        final ctrl = TextEditingController();
                        ctrl.addListener(() { if (mounted) setState(() {}); });
                        _perDiemItems.add({
                          'name': '',
                          'icon': Icons.receipt_rounded,
                          'color': AppColors.accent,
                          'ctrl': ctrl,
                          'isPct': false,
                        });
                      }),
                      onRemovePerDiem: (i) => setState(() {
                        (_perDiemItems[i]['ctrl'] as TextEditingController).dispose();
                        _perDiemItems.removeAt(i);
                      }),
                      onTogglePerDiemPct: (i) => setState(
                          () => _perDiemItems[i]['isPct'] = !(_perDiemItems[i]['isPct'] as bool)),
                      onAcademicsEnabled:     (v) => setState(() => _academicsEnabled     = v),
                      onAcademicsIsPct:       (v) => setState(() => _academicsIsPct       = v),
                      onDiscretionaryEnabled: (v) => setState(() => _discretionaryEnabled = v),
                      onDiscretionaryIsPct:   (v) => setState(() => _discretionaryIsPct   = v),
                      onSavingsEnabled:       (v) => setState(() => _savingsEnabled       = v),
                      onSavingsManual:        (v) => setState(() => _savingsManual        = v),
                      onSavingsIsPct:         (v) => setState(() => _savingsIsPct         = v),
                      onCustomCatChanged:     () => setState(() {}),
                      onAddCustomCat:         () => setState(() {
                        _customCats.add({
                          'key':                'custom_${DateTime.now().millisecondsSinceEpoch}',
                          'name':               '',
                          'icon':               Icons.folder_rounded,
                          'color':              AppColors.accent,
                          'dailyAmount':        0.0,
                        });
                      }),
                      onRemoveCustomCat:      (i) => setState(() => _customCats.removeAt(i)),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
                child: _BottomNav(
                    step: _step,
                    onBack: _step > 0 ? _back : null,
                    onNext: _next),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Progress header
// ─────────────────────────────────────────────────────────────
class _ProgressHeader extends StatelessWidget {
  final int step;
  const _ProgressHeader({required this.step});
  static const _titles    = ['Class Schedule',   'Your Allowance',                  'Budget Allocation'];
  static const _subtitles = ['Add your subjects and set reminders', 'How much do you receive and how often?', 'Divide your daily allowance'];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: List.generate(3, (i) => Expanded(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            margin: const EdgeInsets.only(right: 6),
            height: 4,
            decoration: BoxDecoration(
              color: i <= step ? AppColors.accent : AppColors.text.withOpacity(0.15),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ))),
        const SizedBox(height: 20),
        Text('Step ${step + 1} of 3', style: GoogleFonts.poppins(fontSize: 12, color: AppColors.accent, fontWeight: FontWeight.w600, letterSpacing: 1.2)),
        const SizedBox(height: 4),
        Text(_titles[step], style: GoogleFonts.poppins(fontSize: 26, fontWeight: FontWeight.bold, color: AppColors.text, height: 1.1)),
        const SizedBox(height: 6),
        Text(_subtitles[step], style: GoogleFonts.poppins(fontSize: 13, color: AppColors.text.withOpacity(0.55))),
        const SizedBox(height: 20),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Step 1 — Class Schedule
// ─────────────────────────────────────────────────────────────
class _Step1Schedule extends StatefulWidget {
  final Map<int, bool> activeDays;
  final Map<int, List<_Subject>> subjects;
  final void Function(int, bool) onDayToggled;
  final VoidCallback onSubjectsChanged;
  const _Step1Schedule({required this.activeDays, required this.subjects, required this.onDayToggled, required this.onSubjectsChanged});
  @override
  State<_Step1Schedule> createState() => _Step1ScheduleState();
}

class _Step1ScheduleState extends State<_Step1Schedule> {
  int? _expandedDay;
  static const _short  = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _labels = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  String _fmt(TimeOfDay t) {
    final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m ${t.period == DayPeriod.am ? "AM" : "PM"}';
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          // Day chips
          // Day chips
          Row(
            children: List.generate(7, (i) {
              final active = widget.activeDays[i] ?? false;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i < 6 ? 4 : 0),
                  child: GestureDetector(
                    onTap: () {
                      widget.onDayToggled(i, !active);
                      setState(() => _expandedDay = !active ? i : (_expandedDay == i ? null : _expandedDay));
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      height: 46,
                      decoration: BoxDecoration(
                        color: active ? AppColors.accent : AppColors.bgMid,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: active ? AppColors.accent : AppColors.text.withOpacity(0.15)),
                      ),
                      child: Center(child: Text(_short[i], style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.w700, color: active ? AppColors.bg : AppColors.text.withOpacity(0.5)))),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 16),
          // Active day cards
         ...List.generate(7, (i) {
            if (!(widget.activeDays[i] ?? false)) return const SizedBox.shrink();
            final subs = widget.subjects[i]!;
            final expanded = _expandedDay == i;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.bgMid,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: expanded ? AppColors.accent.withOpacity(0.4) : AppColors.text.withOpacity(0.1)),
                ),
                child: Column(children: [
                  GestureDetector(
                    onTap: () => setState(() => _expandedDay = expanded ? null : i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(children: [
                        Container(
                          width: 32, height: 32,
                          decoration: BoxDecoration(color: AppColors.accent.withOpacity(0.15), borderRadius: BorderRadius.circular(8)),
                          child: Center(child: Text(_short[i], style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.accent))),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Text(_labels[i], style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.text))),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: AppColors.accent.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
                          child: Text('${subs.length} subject${subs.length != 1 ? "s" : ""}', style: GoogleFonts.poppins(fontSize: 10, color: AppColors.accent, fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 8),
                        Icon(expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, color: AppColors.text.withOpacity(0.4), size: 20),
                      ]),
                    ),
                  ),
                  if (expanded) ...[
                    Divider(height: 1, color: AppColors.text.withOpacity(0.08)),
                    ...List.generate(subs.length, (si) {
                      final sub = subs[si];
                      return Container(
                        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.bg.withOpacity(0.5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.text.withOpacity(0.08)),
                        ),
                        child: Column(children: [
                          Row(children: [
                            Expanded(
                              child: TextField(
                                onChanged: (v) { sub.name = v; widget.onSubjectsChanged(); },
                                style: GoogleFonts.poppins(fontSize: 13, color: AppColors.text, fontWeight: FontWeight.w600),
                                decoration: InputDecoration(
                                  hintText: 'Subject name (e.g. Math)',
                                  hintStyle: GoogleFonts.poppins(fontSize: 13, color: AppColors.text.withOpacity(0.3)),
                                  border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: () { setState(() => subs.removeAt(si)); widget.onSubjectsChanged(); },
                              child: Icon(Icons.close_rounded, size: 16, color: AppColors.text.withOpacity(0.3)),
                            ),
                          ]),
                          const SizedBox(height: 10),
                          Row(children: [
                            GestureDetector(
                              onTap: () async {
                                final picked = await showTimePicker(context: context, initialTime: sub.time);
                                if (picked != null) { setState(() => sub.time = picked); widget.onSubjectsChanged(); }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: AppColors.accent.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: AppColors.accent.withOpacity(0.25)),
                                ),
                                child: Row(children: [
                                  Icon(Icons.access_time_rounded, size: 12, color: AppColors.accent),
                                  const SizedBox(width: 5),
                                  Text(_fmt(sub.time), style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.accent)),
                                ]),
                              ),
                            ),
                            const SizedBox(width: 6),
                            ...[5, 10, 15, 30].map((mins) {
                              final sel = sub.notifyMinutes == mins;
                              return GestureDetector(
                                onTap: () { setState(() => sub.notifyMinutes = mins); widget.onSubjectsChanged(); },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  margin: const EdgeInsets.only(right: 4),
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: sel ? AppColors.accent : AppColors.text.withOpacity(0.07),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text('${mins}m', style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.w700, color: sel ? AppColors.bg : AppColors.text.withOpacity(0.4))),
                                ),
                              );
                            }),
                          ]),
                        ]),
                      );
                    }),
                    GestureDetector(
                      onTap: () => setState(() => subs.add(_Subject(name: '', time: const TimeOfDay(hour: 8, minute: 0)))),
                      child: Container(
                        margin: const EdgeInsets.all(12),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.accent.withOpacity(0.25)),
                        ),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.add_rounded, size: 16, color: AppColors.accent),
                          const SizedBox(width: 6),
                          Text('Add Subject', style: GoogleFonts.poppins(fontSize: 12, color: AppColors.accent, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                    ),
                  ],
                ]),
              ),
            );
          }),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.accent.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.accent.withOpacity(0.2)),
            ),
            child: Row(children: [
              Icon(Icons.info_outline_rounded, size: 16, color: AppColors.accent.withOpacity(0.8)),
              const SizedBox(width: 10),
              Expanded(child: Text('You can add or edit schedules anytime from the drawer (inside the class alerts).', style: GoogleFonts.poppins(fontSize: 12, color: AppColors.text.withOpacity(0.6), height: 1.4))),
            ]),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Step 2 — Allowance
// ─────────────────────────────────────────────────────────────
class _Step2Allowance extends StatelessWidget {
  final int freqIndex;
  final TextEditingController controller;
  final double dailyRate;
  final void Function(int) onFreqChanged;
  const _Step2Allowance({required this.freqIndex, required this.controller, required this.dailyRate, required this.onFreqChanged});

  static const _labels = ['Daily', 'Weekly', 'Monthly'];
  static const _icons  = [Icons.today_rounded, Icons.date_range_rounded, Icons.calendar_month_rounded];
  static const _descs  = ['Received every school day', 'Received once a week', 'Received once a month'];

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('How often do you receive allowance?', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text.withOpacity(0.7))),
        const SizedBox(height: 12),
        Row(children: List.generate(3, (i) {
          final active = freqIndex == i;
          return Expanded(child: Padding(
            padding: EdgeInsets.only(right: i < 2 ? 8 : 0),
            child: GestureDetector(
              onTap: () => onFreqChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: active ? AppColors.accent : AppColors.bgMid,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: active ? AppColors.accent : AppColors.text.withOpacity(0.12)),
                ),
                child: Column(children: [
                  Icon(_icons[i], size: 22, color: active ? AppColors.bg : AppColors.text.withOpacity(0.5)),
                  const SizedBox(height: 6),
                  Text(_labels[i], style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: active ? AppColors.bg : AppColors.text.withOpacity(0.6))),
                ]),
              ),
            ),
          ));
        })),
        const SizedBox(height: 6),
        Text(_descs[freqIndex], style: GoogleFonts.poppins(fontSize: 12, color: AppColors.accent.withOpacity(0.8))),
        const SizedBox(height: 24),
        Text('How much do you receive?', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text.withOpacity(0.7))),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(color: AppColors.bgMid, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.text.withOpacity(0.12))),
          child: Row(children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text('₱', style: GoogleFonts.poppins(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.accent))),
            Expanded(child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
              style: GoogleFonts.poppins(fontSize: 28, fontWeight: FontWeight.bold, color: AppColors.text),
              decoration: InputDecoration(
                hintText: '0.00',
                hintStyle: GoogleFonts.poppins(fontSize: 28, fontWeight: FontWeight.bold, color: AppColors.text.withOpacity(0.2)),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 18),
              ),
            )),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(_labels[freqIndex].toLowerCase(), style: GoogleFonts.poppins(fontSize: 13, color: AppColors.text.withOpacity(0.35)))),
          ]),
        ),
        if (dailyRate > 0) ...[
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: AppColors.accent.withOpacity(0.08), borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.accent.withOpacity(0.2))),
            child: Column(children: [
              Text('Your estimated daily allowance', style: GoogleFonts.poppins(fontSize: 12, color: AppColors.text.withOpacity(0.55))),
              const SizedBox(height: 4),
              Text('₱${dailyRate.toStringAsFixed(2)}', style: GoogleFonts.poppins(fontSize: 32, fontWeight: FontWeight.bold, color: AppColors.accent)),
              Text('per school day', style: GoogleFonts.poppins(fontSize: 12, color: AppColors.text.withOpacity(0.4))),
            ]),
          ),
        ],
        const SizedBox(height: 20),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Step 3 — Budget Allocation
// ─────────────────────────────────────────────────────────────
class _Step3Budget extends StatelessWidget {
  final double dailyRate;
  final bool categoryAccrualFromMonthStart;
  final ValueChanged<bool> onCategoryAccrualFromMonthStart;
  final List<Map<String, dynamic>> perDiemItems;
  final TextEditingController academicsCtrl;
  final bool academicsIsPct, academicsEnabled;
  final TextEditingController discretionaryCtrl;
  final bool discretionaryIsPct, discretionaryEnabled;
  final bool savingsEnabled;
  final TextEditingController savingsCtrl;
  final bool savingsIsPct, savingsManual;
  final double savingsRemainder, totalAllocated;
  final VoidCallback onPerDiemChanged, onAddPerDiem;
  final void Function(int) onRemovePerDiem, onTogglePerDiemPct;
  final ValueChanged<bool> onAcademicsEnabled, onAcademicsIsPct;
  final ValueChanged<bool> onDiscretionaryEnabled, onDiscretionaryIsPct;
  final ValueChanged<bool> onSavingsEnabled, onSavingsManual, onSavingsIsPct;
  final List<Map<String, dynamic>> customCats;
  final VoidCallback onCustomCatChanged, onAddCustomCat;
  final void Function(int) onRemoveCustomCat;

  const _Step3Budget({
    required this.dailyRate,
    required this.categoryAccrualFromMonthStart,
    required this.onCategoryAccrualFromMonthStart,
    required this.perDiemItems,
    required this.academicsCtrl, required this.academicsIsPct, required this.academicsEnabled,
    required this.discretionaryCtrl, required this.discretionaryIsPct, required this.discretionaryEnabled,
    required this.savingsEnabled, required this.savingsCtrl, required this.savingsIsPct,
    required this.savingsManual, required this.savingsRemainder, required this.totalAllocated,
    required this.customCats,
    required this.onPerDiemChanged, required this.onAddPerDiem,
    required this.onRemovePerDiem, required this.onTogglePerDiemPct,
    required this.onAcademicsEnabled, required this.onAcademicsIsPct,
    required this.onDiscretionaryEnabled, required this.onDiscretionaryIsPct,
    required this.onSavingsEnabled, required this.onSavingsManual, required this.onSavingsIsPct,
    required this.onCustomCatChanged, required this.onAddCustomCat, required this.onRemoveCustomCat,
  });

  @override
  Widget build(BuildContext context) {
    final isOver   = totalAllocated > dailyRate + 0.005;
    final progress = dailyRate > 0 ? (totalAllocated / dailyRate).clamp(0.0, 1.0) : 0.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Summary bar
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.bgMid, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.text.withOpacity(0.1))),
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('Daily: ₱${dailyRate.toStringAsFixed(2)}', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text.withOpacity(0.7))),
              Text(
                isOver ? '₱${(totalAllocated - dailyRate).toStringAsFixed(2)} over' : '₱${(dailyRate - totalAllocated).toStringAsFixed(2)} left',
                style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700, color: isOver ? AppColors.danger : AppColors.tealGreen),
              ),
            ]),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress, minHeight: 6,
                backgroundColor: AppColors.text.withOpacity(0.1),
                valueColor: AlwaysStoppedAnimation<Color>(isOver ? AppColors.danger : AppColors.accent),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 16),

        // ── Global accrual start (all budget buckets) ───────────
        Text('When balances start building', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.text)),
        const SizedBox(height: 6),
        Text('Applies to Per Diem, Academics, Discretionary, Savings, and custom categories.', style: GoogleFonts.poppins(fontSize: 11, color: AppColors.text.withOpacity(0.45), height: 1.35)),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: () => onCategoryAccrualFromMonthStart(true),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: categoryAccrualFromMonthStart ? AppColors.accent.withOpacity(0.1) : AppColors.bgMid,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: categoryAccrualFromMonthStart ? AppColors.accent.withOpacity(0.35) : AppColors.text.withOpacity(0.08)),
            ),
            child: Row(children: [
              Icon(Icons.calendar_month_rounded, size: 18, color: categoryAccrualFromMonthStart ? AppColors.accent : AppColors.text.withOpacity(0.45)),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('From 1st of this month', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: categoryAccrualFromMonthStart ? AppColors.accent : AppColors.text)),
                Text('Counts school days from the 1st through today.', style: GoogleFonts.poppins(fontSize: 10, color: AppColors.text.withOpacity(0.38), height: 1.3)),
              ])),
              Icon(categoryAccrualFromMonthStart ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, size: 18, color: categoryAccrualFromMonthStart ? AppColors.accent : AppColors.text.withOpacity(0.28)),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: () => onCategoryAccrualFromMonthStart(false),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: !categoryAccrualFromMonthStart ? AppColors.accent.withOpacity(0.1) : AppColors.bgMid,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: !categoryAccrualFromMonthStart ? AppColors.accent.withOpacity(0.35) : AppColors.text.withOpacity(0.08)),
            ),
            child: Row(children: [
              Icon(Icons.flag_rounded, size: 18, color: !categoryAccrualFromMonthStart ? AppColors.accent : AppColors.text.withOpacity(0.45)),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('From when you finish setup', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: !categoryAccrualFromMonthStart ? AppColors.accent : AppColors.text)),
                Text('Counts school days starting today only.', style: GoogleFonts.poppins(fontSize: 10, color: AppColors.text.withOpacity(0.38), height: 1.3)),
              ])),
              Icon(!categoryAccrualFromMonthStart ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, size: 18, color: !categoryAccrualFromMonthStart ? AppColors.accent : AppColors.text.withOpacity(0.28)),
            ]),
          ),
        ),
        const SizedBox(height: 20),

        // ── PER DIEM ─────────────────────────────────────────
        Row(children: [
          Container(width: 32, height: 32, decoration: BoxDecoration(color: const Color(0xFFE8A870).withOpacity(0.15), borderRadius: BorderRadius.circular(8)),
            child: const Icon(Icons.wb_sunny_rounded, size: 16, color: Color(0xFFE8A870))),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('Per Diem', style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.text)),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: const Color(0xFFE8A870).withOpacity(0.15), borderRadius: BorderRadius.circular(4)),
                child: Text('required', style: GoogleFonts.poppins(fontSize: 9, fontWeight: FontWeight.w700, color: const Color(0xFFE8A870))),
              ),
            ]),
            Text('Auto-deducted every school day', style: GoogleFonts.poppins(fontSize: 11, color: AppColors.text.withOpacity(0.45))),
          ])),
        ]),
        const SizedBox(height: 10),
        ...List.generate(perDiemItems.length, (i) {
          final item    = perDiemItems[i];
          final isFixed = !(item['isPct'] as bool);
          final canEdit = i >= 2;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: AppColors.bgMid, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.text.withOpacity(0.07))),
              child: Row(children: [
                Container(width: 30, height: 30, decoration: BoxDecoration(color: (item['color'] as Color).withOpacity(0.15), borderRadius: BorderRadius.circular(8)),
                  child: Icon(item['icon'] as IconData, size: 15, color: item['color'] as Color)),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: canEdit
                    ? TextField(
                        onChanged: (v) { item['name'] = v; onPerDiemChanged(); },
                        style: GoogleFonts.poppins(fontSize: 12, color: AppColors.text, fontWeight: FontWeight.w600),
                        decoration: InputDecoration(hintText: 'Item name', hintStyle: GoogleFonts.poppins(fontSize: 12, color: AppColors.text.withOpacity(0.3)), border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero),
                      )
                    : Text(item['name'] as String, style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text)),
                ),
                GestureDetector(
                  onTap: () => onTogglePerDiemPct(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: (item['color'] as Color).withOpacity(0.12), borderRadius: BorderRadius.circular(6), border: Border.all(color: (item['color'] as Color).withOpacity(0.3))),
                    child: Text(isFixed ? '₱' : '%', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.bold, color: item['color'] as Color)),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(width: 70, child: TextField(
                  controller: item['ctrl'] as TextEditingController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
                  textAlign: TextAlign.right,
                  onChanged: (_) => onPerDiemChanged(),
                  style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.text),
                  decoration: InputDecoration(hintText: isFixed ? '0.00' : '0%', hintStyle: GoogleFonts.poppins(fontSize: 14, color: AppColors.text.withOpacity(0.2)), border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero),
                )),
                if (canEdit) ...[
                  const SizedBox(width: 6),
                  GestureDetector(onTap: () => onRemovePerDiem(i), child: Icon(Icons.remove_circle_outline_rounded, size: 18, color: AppColors.danger.withOpacity(0.6))),
                ],
              ]),
            ),
          );
        }),
        GestureDetector(
          onTap: onAddPerDiem,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
            decoration: BoxDecoration(color: const Color(0xFFE8A870).withOpacity(0.07), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE8A870).withOpacity(0.2))),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.add_rounded, size: 14, color: Color(0xFFE8A870)),
              const SizedBox(width: 6),
              Text('Add custom item', style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFFE8A870), fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
        const SizedBox(height: 20),

        // ── ACADEMICS ────────────────────────────────────────
        _OptionalCategorySection(
          title: 'Academics', subtitle: 'Accumulates each school day',
          icon: Icons.school_rounded, color: const Color(0xFF9B88E8),
          enabled: academicsEnabled, controller: academicsCtrl,
          isPct: academicsIsPct, dailyRate: dailyRate,
          onToggle: onAcademicsEnabled, onTogglePct: () => onAcademicsIsPct(!academicsIsPct),
        ),
        const SizedBox(height: 12),

        // ── DISCRETIONARY ────────────────────────────────────
        _OptionalCategorySection(
          title: 'Discretionary', subtitle: 'Extra / miscellaneous expenses',
          icon: Icons.wallet_rounded, color: const Color(0xFF4A90D9),
          enabled: discretionaryEnabled, controller: discretionaryCtrl,
          isPct: discretionaryIsPct, dailyRate: dailyRate,
          onToggle: onDiscretionaryEnabled, onTogglePct: () => onDiscretionaryIsPct(!discretionaryIsPct),
        ),
        const SizedBox(height: 12),

        // ── SAVINGS ──────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.bgMid,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: savingsEnabled ? const Color(0xFF3BBFA3).withOpacity(0.4) : AppColors.text.withOpacity(0.08)),
          ),
          child: Column(children: [
            Row(children: [
              Container(width: 36, height: 36, decoration: BoxDecoration(color: const Color(0xFF3BBFA3).withOpacity(0.15), borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.savings_rounded, size: 18, color: Color(0xFF3BBFA3))),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Savings', style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.text)),
                Text('Gets leftover amount automatically', style: GoogleFonts.poppins(fontSize: 11, color: AppColors.text.withOpacity(0.45))),
              ])),
              Switch(value: savingsEnabled, onChanged: onSavingsEnabled, activeColor: const Color(0xFF3BBFA3)),
            ]),
            if (savingsEnabled) ...[
              const SizedBox(height: 12),
              if (!savingsManual)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: const Color(0xFF3BBFA3).withOpacity(0.08), borderRadius: BorderRadius.circular(10)),
                  child: Row(children: [
                    Text('Auto: ', style: GoogleFonts.poppins(fontSize: 12, color: AppColors.text.withOpacity(0.5))),
                    Text('₱${savingsRemainder.toStringAsFixed(2)} / day', style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF3BBFA3))),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => onSavingsManual(true),
                      child: Text('Set manually', style: GoogleFonts.poppins(fontSize: 11, color: AppColors.text.withOpacity(0.4), decoration: TextDecoration.underline)),
                    ),
                  ]),
                )
              else
                Row(children: [
                  Expanded(child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: AppColors.bg.withOpacity(0.4), borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.text.withOpacity(0.07))),
                    child: Row(children: [
                      GestureDetector(
                        onTap: () => onSavingsIsPct(!savingsIsPct),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(color: const Color(0xFF3BBFA3).withOpacity(0.12), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFF3BBFA3).withOpacity(0.3))),
                          child: Text(savingsIsPct ? '%' : '₱', style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF3BBFA3))),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(
                        controller: savingsCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
                        textAlign: TextAlign.right,
                        style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.text),
                        decoration: InputDecoration(hintText: savingsIsPct ? '0%' : '0.00', hintStyle: GoogleFonts.poppins(fontSize: 14, color: AppColors.text.withOpacity(0.2)), border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero),
                      )),
                    ]),
                  )),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () => onSavingsManual(false),
                    child: Text('Use auto', style: GoogleFonts.poppins(fontSize: 11, color: AppColors.text.withOpacity(0.4), decoration: TextDecoration.underline)),
                  ),
                ]),
            ],
          ]),
        ),
        const SizedBox(height: 20),

        // ── CUSTOM CATEGORIES ─────────────────────────────────
        Row(children: [
          Container(width: 32, height: 32,
            decoration: BoxDecoration(color: AppColors.accent.withOpacity(0.12), borderRadius: BorderRadius.circular(8)),
            child: Icon(Icons.add_circle_outline_rounded, size: 16, color: AppColors.accent)),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Custom Categories', style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.text)),
            Text('Create your own accumulating budget bucket', style: GoogleFonts.poppins(fontSize: 11, color: AppColors.text.withOpacity(0.45))),
          ])),
        ]),
        const SizedBox(height: 10),

        ...List.generate(customCats.length, (i) {
          final cat = customCats[i];
          return _CustomCategoryCard(
            cat: cat, index: i,
            onChanged: onCustomCatChanged,
            onRemove: () => onRemoveCustomCat(i),
          );
        }),

        GestureDetector(
          onTap: onAddCustomCat,
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
            decoration: BoxDecoration(
              color: AppColors.accent.withOpacity(0.07),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.accent.withOpacity(0.2), style: BorderStyle.solid),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.add_rounded, size: 14, color: AppColors.accent),
              const SizedBox(width: 6),
              Text('Add custom category', style: GoogleFonts.poppins(fontSize: 12, color: AppColors.accent, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),

        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.accent.withOpacity(0.07), borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.accent.withOpacity(0.15))),
          child: Row(children: [
            Icon(Icons.info_outline_rounded, size: 14, color: AppColors.accent.withOpacity(0.7)),
            const SizedBox(width: 8),
            Expanded(child: Text('Custom categories accumulate daily like Academics & Discretionary. You can edit them anytime in the Wallet screen.', style: GoogleFonts.poppins(fontSize: 11, color: AppColors.text.withOpacity(0.55), height: 1.4))),
          ]),
        ),
        const SizedBox(height: 20),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Custom Category Card (onboarding Step 3)
// ─────────────────────────────────────────────────────────────
class _CustomCategoryCard extends StatefulWidget {
  final Map<String, dynamic> cat;
  final int index;
  final VoidCallback onChanged;
  final VoidCallback onRemove;
  const _CustomCategoryCard({required this.cat, required this.index, required this.onChanged, required this.onRemove});
  @override State<_CustomCategoryCard> createState() => _CustomCategoryCardState();
}

class _CustomCategoryCardState extends State<_CustomCategoryCard> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _amountCtrl;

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

  @override
  Widget build(BuildContext context) {
    final color = widget.cat['color'] as Color;
    final icon  = widget.cat['icon']  as IconData;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.bgMid,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Header row
        Row(children: [
          GestureDetector(
            onTap: () => _showIconPicker(context, color, icon),
            child: Container(
              width: 38, height: 38,
              decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(10), border: Border.all(color: color.withOpacity(0.3))),
              child: Icon(icon, size: 19, color: color),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: TextField(
            controller: _nameCtrl,
            style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.text),
            decoration: InputDecoration(
              hintText: 'Category name…',
              hintStyle: GoogleFonts.poppins(fontSize: 14, color: AppColors.text.withOpacity(0.3)),
              border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero,
            ),
          )),
          GestureDetector(
            onTap: widget.onRemove,
            child: Icon(Icons.remove_circle_outline_rounded, size: 20, color: AppColors.text.withOpacity(0.3)),
          ),
        ]),

        const SizedBox(height: 10),

        // Color row
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: _palette.map((c) {
            final sel = c.value == color.value;
            return GestureDetector(
              onTap: () { setState(() => widget.cat['color'] = c); widget.onChanged(); },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 130),
                width: 26, height: 26,
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(color: sel ? Colors.white : Colors.transparent, width: 2.5),
                ),
                child: sel ? const Icon(Icons.check_rounded, size: 13, color: Colors.white) : null,
              ),
            );
          }).toList()),
        ),

        const SizedBox(height: 10),

        // Amount row
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: AppColors.bg.withOpacity(0.4), borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.text.withOpacity(0.07))),
          child: Row(children: [
            Text('₱', style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(width: 8),
            Expanded(child: TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
              textAlign: TextAlign.right,
              style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.text),
              decoration: InputDecoration(
                hintText: '0.00 / day',
                hintStyle: GoogleFonts.poppins(fontSize: 13, color: AppColors.text.withOpacity(0.25)),
                border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero,
              ),
            )),
            Text('/ day', style: GoogleFonts.poppins(fontSize: 11, color: AppColors.text.withOpacity(0.35))),
          ]),
        ),
      ]),
    );
  }

  void _showIconPicker(BuildContext context, Color currentColor, IconData currentIcon) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 28),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: AppColors.bgDeep, borderRadius: BorderRadius.circular(24)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 36, height: 4, margin: const EdgeInsets.only(bottom: 16), decoration: BoxDecoration(color: Colors.white.withOpacity(0.18), borderRadius: BorderRadius.circular(2))),
          Text('Pick an Icon', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.text)),
          const SizedBox(height: 16),
          Wrap(spacing: 12, runSpacing: 12, children: _icons.map((ic) {
            final sel = ic == currentIcon;
            return GestureDetector(
              onTap: () { setState(() => widget.cat['icon'] = ic); widget.onChanged(); Navigator.pop(context); },
              child: Container(
                width: 48, height: 48,
                decoration: BoxDecoration(
                  color: sel ? currentColor.withOpacity(0.2) : AppColors.text.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: sel ? currentColor.withOpacity(0.6) : Colors.transparent, width: 1.5),
                ),
                child: Icon(ic, color: sel ? currentColor : AppColors.text.withOpacity(0.5), size: 22),
              ),
            );
          }).toList()),
        ]),
      ),
    );
  }
}

class _OptionalCategorySection extends StatelessWidget {
  final String title, subtitle;
  final IconData icon;
  final Color color;
  final bool enabled;
  final TextEditingController controller;
  final bool isPct;
  final double dailyRate;
  final ValueChanged<bool> onToggle;
  final VoidCallback onTogglePct;

  const _OptionalCategorySection({
    required this.title, required this.subtitle, required this.icon, required this.color,
    required this.enabled, required this.controller, required this.isPct, required this.dailyRate,
    required this.onToggle, required this.onTogglePct,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.bgMid,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: enabled ? color.withOpacity(0.4) : AppColors.text.withOpacity(0.08)),
      ),
      child: Column(children: [
        Row(children: [
          Container(width: 36, height: 36, decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 18, color: color)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.text)),
            Text(subtitle, style: GoogleFonts.poppins(fontSize: 11, color: AppColors.text.withOpacity(0.45))),
          ])),
          Switch(value: enabled, onChanged: onToggle, activeColor: color),
        ]),
        if (enabled) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: AppColors.bg.withOpacity(0.4), borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.text.withOpacity(0.07))),
            child: Row(children: [
              GestureDetector(
                onTap: onTogglePct,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(6), border: Border.all(color: color.withOpacity(0.3))),
                  child: Text(isPct ? '%' : '₱', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.bold, color: color)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: TextField(
                controller: controller,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
                textAlign: TextAlign.right,
                style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.text),
                decoration: InputDecoration(
                  hintText: isPct ? '0%' : '0.00',
                  hintStyle: GoogleFonts.poppins(fontSize: 15, color: AppColors.text.withOpacity(0.2)),
                  border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero,
                ),
              )),
              if (isPct && dailyRate > 0) ...[
                const SizedBox(width: 8),
                Text(
                  '= ₱${(dailyRate * (double.tryParse(controller.text.trim()) ?? 0) / 100).toStringAsFixed(2)}',
                  style: GoogleFonts.poppins(fontSize: 11, color: color.withOpacity(0.7)),
                ),
              ],
            ]),
          ),
        ],
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Bottom nav
// ─────────────────────────────────────────────────────────────
class _BottomNav extends StatelessWidget {
  final int step;
  final VoidCallback? onBack;
  final VoidCallback onNext;
  const _BottomNav({required this.step, required this.onBack, required this.onNext});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      if (onBack != null) ...[
        GestureDetector(
          onTap: onBack,
          child: Container(
            width: 52, height: 52,
            decoration: BoxDecoration(color: AppColors.bgMid, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.text.withOpacity(0.15))),
            child: Icon(Icons.arrow_back_rounded, color: AppColors.text.withOpacity(0.7)),
          ),
        ),
        const SizedBox(width: 12),
      ],
      Expanded(child: GestureDetector(
        onTap: onNext,
        child: Container(
          height: 52,
          decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(14)),
          child: Center(child: Text(step < 2 ? 'Continue' : 'Get Started', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.bg))),
        ),
      )),
    ]);
  }
}