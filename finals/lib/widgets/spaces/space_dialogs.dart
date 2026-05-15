import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:open_file/open_file.dart';
import '../../constants/colors.dart';
import '../../models/space.dart';
import '../../models/app_notification.dart';
import '../../store/space_store.dart';
import '../../store/auth_store.dart';
import '../../store/task_store.dart';
import '../../widgets/spaces/space_detail_sheet.dart'; // for InviteCodeRow
import '../../constants/app_colors.dart';

// ─────────────────────────────────────────────────────────────
// Add Member
// ─────────────────────────────────────────────────────────────
void showAddMemberDialog(
  BuildContext context,
  Space space, {
  required VoidCallback onMemberAdded,
}) {
  final ctrl = TextEditingController();
  String? error;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => Dialog(
        backgroundColor: AppColors.bgDeep,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.person_add_alt_1_rounded,
                    color: space.accentColor, size: 20),
                const SizedBox(width: 10),
                Text(
                  'Add Member',
                  style: TextStyle(
                    color: AppColors.text,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ]),

              const SizedBox(height: 16),

              Text(
                'Enter User ID',
                style: TextStyle(
                  color: AppColors.text.withOpacity(0.5),
                  fontSize: 11,
                  letterSpacing: 0.6,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Ask the user to share their #ID from the drawer.',
                style: TextStyle(
                  color: AppColors.text.withOpacity(0.3),
                  fontSize: 11,
                ),
              ),

              const SizedBox(height: 6),

              TextField(
                controller: ctrl,
                autofocus: false,
                maxLength: 9, // # + 8 hex chars
                inputFormatters: [
                  // Allow only # prefix + hex characters
                  FilteringTextInputFormatter.allow(RegExp(r'[#0-9a-fA-F]')),
                ],
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 14,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: '#a1b2c3d4',
                  counterText: '',
                  hintStyle: TextStyle(
                    color: AppColors.text.withOpacity(0.25),
                  ),
                  filled: true,
                  fillColor: AppColors.text.withOpacity(0.06),

                  prefixIcon: Icon(
                    Icons.alternate_email_rounded,
                    color: AppColors.text.withOpacity(0.35),
                    size: 16,
                  ),

                  errorText: error,

                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),

                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        BorderSide(color: AppColors.text.withOpacity(0.1)),
                  ),

                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        BorderSide(color: AppColors.text.withOpacity(0.1)),
                  ),

                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: space.accentColor,
                      width: 1.5,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              Row(children: [
                Expanded(
                  child: Divider(
                    color: AppColors.text.withOpacity(0.1),
                    height: 1,
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    'or share invite code',
                    style: TextStyle(
                      color: AppColors.text.withOpacity(0.3),
                      fontSize: 10,
                    ),
                  ),
                ),
                Expanded(
                  child: Divider(
                    color: AppColors.text.withOpacity(0.1),
                    height: 1,
                  ),
                ),
              ]),

              const SizedBox(height: 12),

              InviteCodeRow(
                space: space,
                setDlg: setDlg,
              ),

              const SizedBox(height: 16),

              Row(children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(
                      'Cancel',
                      style: TextStyle(
                        color: AppColors.text.withOpacity(0.45),
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: space.accentColor,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () async {
                      final raw = ctrl.text.trim();
                      if (raw.isEmpty) {
                        setDlg(() => error = 'Please enter a User ID');
                        return;
                      }

                      // Strip leading # then validate it's an 8-char hex ID.
                      final cleaned = raw.startsWith('#') ? raw.substring(1) : raw;
                      final validId = RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(cleaned);
                      if (!validId) {
                        setDlg(() => error = 'Enter a valid User ID');
                        return;
                      }

                      // Resolve the typed ID to a real display name.
                      final resolvedName = AuthStore.instance.nameForId(cleaned);
                      if (resolvedName == null) {
                        setDlg(() => error = 'No user found with that ID');
                        return;
                      }

                      // Don't add yourself or someone already in the space.
                      if (resolvedName == AuthStore.instance.displayName) {
                        setDlg(() => error = "That's you!");
                        return;
                      }
                      if (space.members.contains(resolvedName)) {
                        setDlg(() => error = 'Already a member');
                        return;
                      }
                      if (space.pendingMembers.contains(resolvedName)) {
                        setDlg(() => error = 'Invite already sent');
                        return;
                      }

                      Navigator.pop(ctx);

                      // Add to pendingMembers — not members — until they accept.
                      space.pendingMembers.add(resolvedName);
                      SpaceStore.instance.save();

                      final invitedId = AuthStore.instance.userIdForName(resolvedName);
                      if (invitedId != null) {
                        // Write the invite into their inbox.
                        await SpaceStore.instance.pushPendingInvite(invitedId, space);

                        // Send a spaceInviteReceived notification so they see it.
                        final notif = AppNotification(
                          id: 'space_invite_${space.inviteCode}_$resolvedName',
                          type: NotificationType.spaceInviteReceived,
                          sourceId: space.inviteCode,
                          spaceInviteCode: space.inviteCode,
                          spaceAccentColor: space.accentColor,
                          title: space.name,
                          subtitle: '${AuthStore.instance.displayName} invited you to join',
                          detail: 'You\'ve been invited to join "${space.name}". Accept or decline in the app drawer.',
                        );
                        await TaskStore.instance.pushInviteNotification(invitedId, notif);
                      }

                      onMemberAdded();
                    },
                    child: const Text('Add'),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────
// Add Task
// ─────────────────────────────────────────────────────────────
void showAddTaskDialog(
  BuildContext context,
  Space space, {
  required void Function(String title, String note) onAdd,
}) {
  final titleCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  String? error;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => Dialog(
        backgroundColor: AppColors.bgDeep,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.checklist_rounded, color: space.accentColor, size: 20),
                const SizedBox(width: 10),
                Text('New Task',
                    style: TextStyle(
                        color: AppColors.text, fontSize: 16, fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 16),
              Text('Task Title',
                  style: TextStyle(
                      color: AppColors.text.withOpacity(0.5),
                      fontSize: 11,
                      letterSpacing: 0.6,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              TextField(
                controller: titleCtrl,
                autofocus: false,
                style: TextStyle(color: AppColors.text, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'e.g. Research references',
                  hintStyle: TextStyle(color: AppColors.text.withOpacity(0.25)),
                  filled: true,
                  fillColor: AppColors.text.withOpacity(0.06),
                  errorText: error,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.text.withOpacity(0.1))),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.text.withOpacity(0.1))),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          BorderSide(color: space.accentColor, width: 1.5)),
                ),
              ),
              const SizedBox(height: 12),
              Text('Note (Optional)',
                  style: TextStyle(
                      color: AppColors.text.withOpacity(0.5),
                      fontSize: 11,
                      letterSpacing: 0.6,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                style: TextStyle(color: AppColors.text, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Add a short note…',
                  hintStyle: TextStyle(color: AppColors.text.withOpacity(0.25)),
                  filled: true,
                  fillColor: AppColors.text.withOpacity(0.06),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.text.withOpacity(0.1))),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.text.withOpacity(0.1))),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          BorderSide(color: space.accentColor, width: 1.5)),
                ),
              ),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text('Cancel',
                        style: TextStyle(color: AppColors.text.withOpacity(0.45))),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: space.accentColor,
                      foregroundColor: AppColors.text,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      final title = titleCtrl.text.trim();
                      if (title.isEmpty) {
                        setDlg(() => error = 'Title is required');
                        return;
                      }
                      onAdd(title, noteCtrl.text.trim());
                      Navigator.pop(ctx);
                    },
                    child: const Text('Add Task'),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────
// Confirm Delete Space
// ─────────────────────────────────────────────────────────────
void showConfirmDeleteSpace(
  BuildContext context,
  Space space, {
  required VoidCallback onConfirm,
}) {
  showDialog(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: AppColors.bgDeep,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.delete_rounded, color: Color(0xFFE87070), size: 36),
            const SizedBox(height: 12),
            Text(
              'Delete Space',
              style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Are you sure you want to delete "${space.name}"? This cannot be undone.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.text.withOpacity(0.6), fontSize: 13),
            ),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('Cancel',
                      style: TextStyle(color: AppColors.text.withOpacity(0.45))),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE87070),
                    foregroundColor: AppColors.text,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    onConfirm();
                  },
                  child: const Text('Delete'),
                ),
              ),
            ]),
          ],
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────
// Confirm Leave Space
// ─────────────────────────────────────────────────────────────
void showConfirmLeaveSpace(
  BuildContext context,
  Space space, {
  required VoidCallback onConfirm,
}) {
  showDialog(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: AppColors.bgDeep,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.exit_to_app_rounded, color: Color(0xFFE87070), size: 36),
            const SizedBox(height: 12),
            Text(
              'Leave Space',
              style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Are you sure you want to leave "${space.name}"?',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.text.withOpacity(0.6), fontSize: 13),
            ),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('Cancel',
                      style: TextStyle(color: AppColors.text.withOpacity(0.45))),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE87070),
                    foregroundColor: AppColors.text,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    onConfirm();
                  },
                  child: const Text('Leave'),
                ),
              ),
            ]),
          ],
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────
// Confirm Kick Member
// ─────────────────────────────────────────────────────────────
void showConfirmKickMember(
  BuildContext context,
  Space space,
  String member, {
  required VoidCallback onConfirm,
}) {
  showDialog(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: AppColors.bgDeep,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.person_remove_rounded,
                color: Color(0xFFE87070), size: 36),
            const SizedBox(height: 12),
            Text('Remove Member',
                style: TextStyle(
                    color: AppColors.text, fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(
              'Remove "$member" from this space?',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.text.withOpacity(0.6), fontSize: 13),
            ),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('Cancel',
                      style: TextStyle(color: AppColors.text.withOpacity(0.45))),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE87070),
                    foregroundColor: AppColors.text,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    onConfirm();
                  },
                  child: const Text('Remove'),
                ),
              ),
            ]),
          ],
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────
// Join Space
// ─────────────────────────────────────────────────────────────
void showJoinSpaceDialog(
  BuildContext context, {
  required bool Function(String code) isAlreadyJoined,
  required Future<String?> Function(String code) onJoin,
}) {
  final ctrl = TextEditingController();
  String? error;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => Dialog(
        backgroundColor: AppColors.bgDeep,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.accent.withOpacity(0.14),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.accent.withOpacity(0.3)),
                  ),
                  child: Icon(Icons.link_rounded, color: AppColors.accent, size: 18),
                ),
                const SizedBox(width: 12),
                Text('Join a Space',
                    style: TextStyle(
                        color: AppColors.text,
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 6),
              Text(
                'Enter the 8-character invite code shared by the space creator.',
                style:
                    TextStyle(color: AppColors.text.withOpacity(0.45), fontSize: 12),
              ),
              const SizedBox(height: 16),
              Text('Invite Code',
                  style: TextStyle(
                      color: AppColors.text.withOpacity(0.5),
                      fontSize: 11,
                      letterSpacing: 0.6,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              TextField(
                controller: ctrl,
                autofocus: false,
                textCapitalization: TextCapitalization.characters,
                maxLength: 8,
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 4,
                ),
                decoration: InputDecoration(
                  hintText: 'XXXXXXXX',
                  hintStyle: TextStyle(
                      color: AppColors.text.withOpacity(0.2),
                      fontSize: 18,
                      letterSpacing: 4,
                      fontWeight: FontWeight.bold),
                  filled: true,
                  fillColor: AppColors.text.withOpacity(0.06),
                  counterText: '',
                  errorText: error,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.text.withOpacity(0.1))),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.text.withOpacity(0.1))),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          BorderSide(color: AppColors.accent, width: 1.5)),
                  errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          const BorderSide(color: Color(0xFFE87070))),
                  focusedErrorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                          color: Color(0xFFE87070), width: 1.5)),
                ),
              ),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text('Cancel',
                        style: TextStyle(color: AppColors.text.withOpacity(0.45))),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.bg,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () async {
                      final code = ctrl.text.trim().toUpperCase();
                      if (code.isEmpty) {
                        setDlg(() => error = 'Enter an invite code');
                        return;
                      }
                      if (code.length < 8) {
                        setDlg(() => error = 'Code must be 8 characters');
                        return;
                      }
                      if (isAlreadyJoined(code)) {
                        setDlg(() => error = "You're already in this space");
                        return;
                      }
                      final joinError = await onJoin(code);
                      if (joinError != null) {
                        setDlg(() => error = joinError);
                        return;
                      }
                      Navigator.pop(ctx);
                    },
                    child: const Text('Join',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    ),
  );
}

void showConfirmDeleteTask(
  BuildContext context,
  SpaceTask task, {
  required VoidCallback onConfirm,
}) {
  showDialog(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: AppColors.bgDeep,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.delete_outline_rounded,
              color: Color(0xFFE87070),
              size: 36,
            ),

            const SizedBox(height: 12),

            Text(
              'Delete Task',
              style: TextStyle(
                color: AppColors.text,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              'Are you sure you want to delete "${task.title}"?',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.text.withOpacity(0.6),
                fontSize: 13,
              ),
            ),

            const SizedBox(height: 20),

            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(
                      'Cancel',
                      style: TextStyle(
                        color: AppColors.text.withOpacity(0.45),
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE87070),
                      foregroundColor: AppColors.text,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      onConfirm();
                    },
                    child: const Text('Delete'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────
// Task Detail Sheet
// ─────────────────────────────────────────────────────────────
class TaskDetailSheet extends StatefulWidget {
  final SpaceTask task;
  final Space space;
  final VoidCallback onCycleStatus;
  final ValueChanged<List<String>> onAssign;
  final ValueChanged<String> onUpdateNotes;
  final ValueChanged<String> onUpdateTitle;
  final ValueChanged<String> onAddAttachment;
  final ValueChanged<SpaceAttachment> onRemoveAttachment;
  final VoidCallback onDelete;
  final String currentUser;

  const TaskDetailSheet({
    super.key,
    required this.task,
    required this.space,
    required this.onCycleStatus,
    required this.onAssign,
    required this.onUpdateNotes,
    required this.onUpdateTitle,
    required this.onAddAttachment,
    required this.onRemoveAttachment,
    required this.onDelete,
    required this.currentUser,
  });

  @override
  State<TaskDetailSheet> createState() => _TaskDetailSheetState();
}

class _TaskDetailSheetState extends State<TaskDetailSheet> {
  late TextEditingController _titleController;
  late TextEditingController _notesController;
  bool _isEditingTitle = false;
  bool _isEditingNotes = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.task.title);
    _notesController = TextEditingController(text: widget.task.description);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _saveTitle() {
    final trimmed = _titleController.text.trim();
    if (trimmed.isEmpty) {
      _titleController.text = widget.task.title;
      setState(() => _isEditingTitle = false);
      return;
    }
    widget.onUpdateTitle(trimmed);
    setState(() => _isEditingTitle = false);
  }

  void _saveNotes() {
    final trimmed = _notesController.text.trim();
    widget.onUpdateNotes(trimmed);
    setState(() => _isEditingNotes = false);
  }

  void _addAttachment() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: false,
      type: FileType.any,
    );
    if (result != null && result.files.isNotEmpty) {
      final file = result.files.first;
      if (file.path == null) return;
      widget.onAddAttachment(file.path!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final task = widget.task;
    final space = widget.space;

    return Container(
      margin: EdgeInsets.fromLTRB(12, 0, 12, 24 + mq.padding.bottom),
      decoration: BoxDecoration(
        color: AppColors.bgDeep,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: space.accentColor.withOpacity(0.25)),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.45), blurRadius: 40, offset: const Offset(0, -4)),
          BoxShadow(color: space.accentColor.withOpacity(0.08), blurRadius: 40, spreadRadius: -4),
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
                      color: space.accentColor.withOpacity(0.14),
                      shape: BoxShape.circle,
                      border: Border.all(color: space.accentColor.withOpacity(0.3)),
                    ),
                    child: Icon(Icons.task_rounded, color: space.accentColor, size: 21),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Task Details', style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.bold)),
                        Text('Manage task information', style: TextStyle(color: AppColors.text.withOpacity(0.4), fontSize: 12)),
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
                  // Title
                  _FieldLabel(label: 'Title', icon: Icons.title_rounded),
                  const SizedBox(height: 8),
                  if (_isEditingTitle)
                    TextField(
                      controller: _titleController,
                      autofocus: true,
                      style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w600),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                      onSubmitted: (_) => _saveTitle(),
                    )
                  else
                    GestureDetector(
                      onTap: () => setState(() => _isEditingTitle = true),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              task.title,
                              style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Icon(Icons.edit_rounded, color: AppColors.text.withOpacity(0.4), size: 16),
                        ],
                      ),
                    ),
                  if (_isEditingTitle) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => setState(() => _isEditingTitle = false),
                          child: Text('Cancel', style: TextStyle(color: AppColors.text.withOpacity(0.5))),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: _saveTitle,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: space.accentColor,
                            foregroundColor: AppColors.bg,
                          ),
                          child: const Text('Save'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 18),

                  // Status
                  _FieldLabel(label: 'Status', icon: Icons.flag_rounded),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: widget.onCycleStatus,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: task.statusColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: task.statusColor.withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, color: task.statusColor, size: 12),
                          const SizedBox(width: 6),
                          Text(task.status, style: TextStyle(color: task.statusColor, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Assigned To
                  _FieldLabel(label: 'Assigned To', icon: Icons.person_rounded),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: task.assignedTo.map((name) {
                      final displayName = name == widget.currentUser ? 'You' : name;
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.text.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(displayName, style: TextStyle(color: AppColors.text, fontSize: 12)),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),

                  // Notes
                  _FieldLabel(label: 'Notes', icon: Icons.notes_rounded),
                  const SizedBox(height: 8),
                  if (_isEditingNotes)
                    TextField(
                      controller: _notesController,
                      maxLines: 3,
                      style: TextStyle(color: AppColors.text, fontSize: 14),
                      decoration: InputDecoration(
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: AppColors.text.withOpacity(0.2)),
                        ),
                        contentPadding: const EdgeInsets.all(12),
                      ),
                    )
                  else
                    GestureDetector(
                      onTap: () => setState(() => _isEditingNotes = true),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.text.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          task.description.isEmpty ? 'Add notes...' : task.description,
                          style: TextStyle(
                            color: task.description.isEmpty ? AppColors.text.withOpacity(0.4) : AppColors.text,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  if (_isEditingNotes) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => setState(() => _isEditingNotes = false),
                          child: Text('Cancel', style: TextStyle(color: AppColors.text.withOpacity(0.5))),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: _saveNotes,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: space.accentColor,
                            foregroundColor: AppColors.bg,
                          ),
                          child: const Text('Save'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 18),

                  // Attachments
                  _FieldLabel(label: 'Attachments', icon: Icons.attach_file_rounded),
                  const SizedBox(height: 8),
                  if (task.attachments.isEmpty)
                    GestureDetector(
                      onTap: _addAttachment,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.text.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.text.withOpacity(0.1)),
                        ),
                        child: Column(
                          children: [
                            Icon(Icons.add_rounded, color: AppColors.text.withOpacity(0.4), size: 24),
                            const SizedBox(height: 8),
                            Text(
                              'Add attachment',
                              style: TextStyle(color: AppColors.text.withOpacity(0.4), fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Column(
                      children: [
                        ...task.attachments.map((attachment) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: GestureDetector(
                            onTap: () => OpenFile.open(attachment.path),
                            child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.text.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Icon(attachment.icon, color: attachment.color, size: 20),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    attachment.name,
                                    style: TextStyle(color: AppColors.text, fontSize: 14),
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => widget.onRemoveAttachment(attachment),
                                  icon: Icon(Icons.close_rounded, color: AppColors.text.withOpacity(0.4), size: 16),
                                ),
                              ],
                            ),
                          )),
                        )),
                        GestureDetector(
                          onTap: _addAttachment,
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.text.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.text.withOpacity(0.1)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.add_rounded, color: AppColors.text.withOpacity(0.4), size: 16),
                                const SizedBox(width: 8),
                                Text(
                                  'Add attachment',
                                  style: TextStyle(color: AppColors.text.withOpacity(0.4), fontSize: 14),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 20),

                  // Delete button
                  Center(
                    child: TextButton(
                      onPressed: widget.onDelete,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFE87070),
                      ),
                      child: const Text('Delete Task'),
                    ),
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

// ─────────────────────────────────────────────────────────────
// Field label
// ─────────────────────────────────────────────────────────────
class _FieldLabel extends StatelessWidget {
  final String label;
  final IconData icon;
  const _FieldLabel({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppColors.subtitle, size: 12),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            color: AppColors.subtitle,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}