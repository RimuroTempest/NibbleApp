import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../constants/app_colors.dart';
import '../store/chat_store.dart';
import '../store/auth_store.dart';
import '../models/conversation.dart';
import 'chat_screen.dart';

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    ChatStore.instance.addListener(_onChanged);
    ChatStore.instance.load();
  }

  @override
  void dispose() {
    ChatStore.instance.removeListener(_onChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onChanged() => setState(() {});

  List<Conversation> get _filtered {
    final convs = ChatStore.instance.conversations;
    if (_query.isEmpty) return convs;
    return convs.where((c) =>
        c.otherUsername.toLowerCase().contains(_query.toLowerCase())).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.text),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          '${AuthStore.instance.username}\'s Chats',
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppColors.text,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.edit_rounded, color: AppColors.text),
            onPressed: _showNewChatDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.bgMid,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.text.withOpacity(0.1)),
              ),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                style: GoogleFonts.poppins(fontSize: 14, color: AppColors.text),
                decoration: InputDecoration(
                  hintText: 'Search',
                  hintStyle: GoogleFonts.poppins(
                      fontSize: 14, color: AppColors.text.withOpacity(0.35)),
                  prefixIcon: Icon(Icons.search_rounded,
                      color: AppColors.text.withOpacity(0.35), size: 20),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),

          // Conversation list
          Expanded(
            child: _filtered.isEmpty
                ? _EmptyState(onNewChat: _showNewChatDialog)
                : ListView.builder(
                    itemCount: _filtered.length,
                    itemBuilder: (_, i) => _ConversationTile(
                      conversation: _filtered[i],
                      onTap: () => _openChat(_filtered[i]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  void _openChat(Conversation conv) {
    ChatStore.instance.markSeen(conv.id);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          conversationId:  conv.id,
          otherUserId:     conv.otherUserId,
          otherUsername:   conv.otherUsername,
          otherAvatarSeed: conv.otherAvatarSeed,
        ),
      ),
    );
  }

  void _showNewChatDialog() {
    final ctrl = TextEditingController();
    String? error;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.bgMid,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.text.withOpacity(0.1)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36, height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.text.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text('New Chat',
                    style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.text)),
                const SizedBox(height: 4),
                Text('Enter the username of the person you want to chat with',
                    style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: AppColors.text.withOpacity(0.5))),
                const SizedBox(height: 16),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  style: GoogleFonts.poppins(fontSize: 14, color: AppColors.text),
                  decoration: InputDecoration(
                    hintText: '@username',
                    hintStyle: GoogleFonts.poppins(
                        fontSize: 14, color: AppColors.text.withOpacity(0.3)),
                    prefixText: '@',
                    prefixStyle: GoogleFonts.poppins(
                        fontSize: 14,
                        color: AppColors.accent,
                        fontWeight: FontWeight.w600),
                    errorText: error,
                    filled: true,
                    fillColor: AppColors.bg,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide:
                            BorderSide(color: AppColors.accent, width: 1.5)),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 14),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    onPressed: () {
                      final username = ctrl.text.trim().toLowerCase();
                      if (username.isEmpty) {
                        setModal(() => error = 'Please enter a username');
                        return;
                      }
                      if (username == AuthStore.instance.username) {
                        setModal(() => error = 'You cannot chat with yourself');
                        return;
                      }
                      final user = AuthStore.instance.userForUsername(username);
                      if (user == null) {
                        setModal(() => error = 'User not found');
                        return;
                      }
                      Navigator.pop(ctx);
                      final convId = ChatStore.instance.startConversation(
                        otherUserId:     user.id,
                        otherUsername:   user.username,
                        otherAvatarSeed: user.avatarSeed,
                      );
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChatScreen(
                            conversationId:  convId,
                            otherUserId:     user.id,
                            otherUsername:   user.username,
                            otherAvatarSeed: user.avatarSeed,
                          ),
                        ),
                      );
                    },
                    child: Text('Start Chat',
                        style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.bg)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Conversation tile
// ─────────────────────────────────────────────────────────────
class _ConversationTile extends StatelessWidget {
  final Conversation conversation;
  final VoidCallback onTap;

  const _ConversationTile({required this.conversation, required this.onTap});

  String _timeAgo(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${t.day}/${t.month}/${t.year}';
  }

  @override
  Widget build(BuildContext context) {
    final conv    = conversation;
    final unread  = !conv.isSeen && !conv.isFromMe && conv.lastMessage.isNotEmpty;
    final statusLabel = conv.isFromMe
        ? (conv.isSeen ? 'Seen' : conv.isDelivered ? 'Delivered' : '')
        : '';

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: AppColors.text.withOpacity(0.06)),
          ),
        ),
        child: Row(
          children: [
            // Avatar
            _Avatar(seed: conv.otherAvatarSeed, size: 50),
            const SizedBox(width: 12),
            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        conv.otherUsername,
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: unread ? FontWeight.bold : FontWeight.w600,
                          color: AppColors.text,
                        ),
                      ),
                      Text(
                        _timeAgo(conv.lastMessageTime),
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: AppColors.text.withOpacity(0.4),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          conv.lastMessage.isEmpty
                              ? 'Say hello! 👋'
                              : conv.isFromMe
                                  ? 'You: ${conv.lastMessage}'
                                  : conv.lastMessage,
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: unread
                                ? AppColors.text
                                : AppColors.text.withOpacity(0.5),
                            fontWeight: unread
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (statusLabel.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Text(
                          statusLabel,
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            color: AppColors.text.withOpacity(0.35),
                          ),
                        ),
                      ],
                      if (unread)
                        Container(
                          width: 10,
                          height: 10,
                          margin: const EdgeInsets.only(left: 6),
                          decoration: BoxDecoration(
                            color: AppColors.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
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
// Avatar widget
// ─────────────────────────────────────────────────────────────
class _Avatar extends StatelessWidget {
  final String seed;
  final double size;
  const _Avatar({required this.seed, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.accent.withOpacity(0.15),
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.accent.withOpacity(0.3), width: 1.5),
      ),
      child: Center(
        child: Text(
          seed.isNotEmpty ? seed[0].toUpperCase() : '?',
          style: GoogleFonts.poppins(
            fontSize: size * 0.4,
            fontWeight: FontWeight.bold,
            color: AppColors.accent,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Empty state
// ─────────────────────────────────────────────────────────────
class _EmptyState extends StatelessWidget {
  final VoidCallback onNewChat;
  const _EmptyState({required this.onNewChat});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.chat_bubble_outline_rounded,
              size: 64, color: AppColors.text.withOpacity(0.1)),
          const SizedBox(height: 16),
          Text('No chats yet',
              style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.text.withOpacity(0.4))),
          const SizedBox(height: 6),
          Text('Start a conversation with another Nibble user',
              style: GoogleFonts.poppins(
                  fontSize: 13, color: AppColors.text.withOpacity(0.3))),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: onNewChat,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('Start a Chat',
                  style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppColors.bg)),
            ),
          ),
        ],
      ),
    );
  }
}