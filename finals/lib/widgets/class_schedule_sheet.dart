import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../models/class_schedule.dart';
import '../store/class_schedule_store.dart';

// ─────────────────────────────────────────────────────────────
// Class Schedule Sheet
// ─────────────────────────────────────────────────────────────
void showClassScheduleSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const ClassScheduleSheet(),
  );
}

class ClassScheduleSheet extends StatefulWidget {
  const ClassScheduleSheet({super.key});

  @override
  State<ClassScheduleSheet> createState() => _ClassScheduleSheetState();
}

class _ClassScheduleSheetState extends State<ClassScheduleSheet> {
  bool _alertsEnabled = true; // TODO: load from store

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);

    return Container(
      margin: EdgeInsets.fromLTRB(12, 0, 12, 24 + mq.padding.bottom),
      decoration: BoxDecoration(
        color: AppColors.bgDeep,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.accent.withOpacity(0.25)),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.45), blurRadius: 40, offset: const Offset(0, -4)),
          BoxShadow(color: AppColors.accent.withOpacity(0.08), blurRadius: 40, spreadRadius: -4),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              width: 36, height: 4,
              margin: const EdgeInsets.only(top: 12),
              decoration: BoxDecoration(
                color: AppColors.text.withOpacity(0.18),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
              child: Row(
                children: [
                  Container(
                    width: 42, height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.accent.withOpacity(0.14),
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.accent.withOpacity(0.3)),
                    ),
                    child: Icon(Icons.schedule_rounded, color: AppColors.accent, size: 21),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Class Schedule', style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.bold)),
                        Text('Weekly view of your classes', style: TextStyle(color: AppColors.text.withOpacity(0.4), fontSize: 12)),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 32, height: 32,
                      decoration: BoxDecoration(
                        color: AppColors.text.withOpacity(0.07),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.close_rounded, color: AppColors.text.withOpacity(0.5), size: 17),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: AppColors.text.withOpacity(0.07)),

            // Content
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Alerts Toggle
                  Row(
                    children: [
                      Icon(Icons.notifications_outlined, color: AppColors.subtitle, size: 16),
                      const SizedBox(width: 8),
                      Text('Class Alerts', style: TextStyle(color: AppColors.subtitle, fontSize: 14, fontWeight: FontWeight.w600)),
                      const Spacer(),
                      Switch(
                        value: _alertsEnabled,
                        onChanged: (value) => setState(() => _alertsEnabled = value),
                        activeColor: AppColors.accent,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Weekly View
                  Text('Weekly Schedule', style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  ListenableBuilder(
                    listenable: ClassScheduleStore.instance,
                    builder: (context, _) {
                      final schedules = ClassScheduleStore.instance.schedules;
                      if (schedules.isEmpty) {
                        return Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(32),
                          decoration: BoxDecoration(
                            color: AppColors.text.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              Icon(Icons.schedule_outlined, color: AppColors.text.withOpacity(0.3), size: 48),
                              const SizedBox(height: 16),
                              Text(
                                'No classes scheduled',
                                style: TextStyle(color: AppColors.text.withOpacity(0.5), fontSize: 16),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Add classes to see your weekly schedule',
                                style: TextStyle(color: AppColors.text.withOpacity(0.4), fontSize: 12),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        );
                      }

                      // Group schedules by day
                      final daySchedules = <int, List<ClassSchedule>>{};
                      for (final schedule in schedules) {
                        for (final day in schedule.days) {
                          daySchedules.putIfAbsent(day, () => []).add(schedule);
                        }
                      }

                      return Column(
                        children: List.generate(7, (index) {
                          final day = index + 1; // 1=Mon, 7=Sun
                          final dayName = ClassSchedule.dayName(day);
                          final dayLabel = ClassSchedule.dayLabel(day);
                          final dayClasses = daySchedules[day] ?? [];

                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.text.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      '$dayLabel - $dayName',
                                      style: TextStyle(color: AppColors.text, fontSize: 14, fontWeight: FontWeight.w600),
                                    ),
                                    const Spacer(),
                                    Text(
                                      '${dayClasses.length} class${dayClasses.length == 1 ? '' : 'es'}',
                                      style: TextStyle(color: AppColors.text.withOpacity(0.5), fontSize: 12),
                                    ),
                                  ],
                                ),
                                if (dayClasses.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  ...dayClasses.map((schedule) => Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 8, height: 8,
                                          decoration: BoxDecoration(
                                            color: AppColors.accent,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                schedule.name,
                                                style: TextStyle(color: AppColors.text, fontSize: 14, fontWeight: FontWeight.w500),
                                              ),
                                              Text(
                                                '${schedule.timeLabel}${schedule.room != null ? ' • ${schedule.room}' : ''}',
                                                style: TextStyle(color: AppColors.text.withOpacity(0.6), fontSize: 12),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  )),
                                ],
                              ],
                            ),
                          );
                        }),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}