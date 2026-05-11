import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../constants/app_colors.dart';
import '../store/chat_store.dart';
import '../store/auth_store.dart';
import '../models/message.dart';

class ChatScreen extends StatefulWidget {
  final String conversationId;
  final String otherUserId;
  final String otherUsername;
  final String otherAvatarSeed;

  const ChatScreen({
    super.key,
    required this.conversationId,
    required this.otherUserId,
    required this.otherUsername,
    required this.otherAvatarSeed,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _ctrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    ChatStore.instance.addListener(_onChanged);
    ChatStore.instance.markSeen(widget.conversationId);
  }

  @override
  void dispose() {
    ChatStore.instance.removeListener(_onChanged);
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    _ctrl.clear();
    await ChatStore.instance.sendMessage(
      otherUserId:     widget.otherUserId,
      otherUsername:   widget.otherUsername,
      otherAvatarSeed: widget.otherAvatarSeed,
      text:            text,
    );
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final messages = ChatStore.instance.messagesFor(widget.conversationId);
    final myId     = AuthStore.instance.userId;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bgMid,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.text),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            _Avatar(seed: widget.otherAvatarSeed, size: 36),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.otherUsername,
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppColors.text,
                  ),
                ),
                Text(
                  'Nibble user',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: AppColors.text.withOpacity(0.45),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // Messages list
          Expanded(
            child: messages.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _Avatar(seed: widget.otherAvatarSeed, size: 64),
                        const SizedBox(height: 12),
                        Text(
                          widget.otherUsername,
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Say hello! 👋',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: AppColors.text.withOpacity(0.4),
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    itemCount: messages.length,
                    itemBuilder: (_, i) {
                      final msg    = messages[i];
                      final isMe   = msg.senderId == myId;
                      final showTime = i == messages.length - 1 ||
                          messages[i + 1].timestamp
                                  .difference(msg.timestamp)
                                  .inMinutes >
                              5;
                      return _MessageBubble(
                        message:  msg,
                        isMe:     isMe,
                        showTime: showTime,
                      );
                    },
                  ),
          ),

          // Input bar
          Container(
            padding: EdgeInsets.fromLTRB(
                12, 10, 12, MediaQuery.of(context).padding.bottom + 10),
            decoration: BoxDecoration(
              color: AppColors.bgMid,
              border: Border(
                  top: BorderSide(color: AppColors.text.withOpacity(0.08))),
            ),
            child: Row(
              children: [
                // Extra action buttons
                GestureDetector(
                  onTap: () {},
                  child: Container(
                    width: 36, height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.text.withOpacity(0.08),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.add_rounded,
                        color: AppColors.text.withOpacity(0.6), size: 20),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () {},
                  child: Icon(Icons.image_outlined,
                      color: AppColors.text.withOpacity(0.5), size: 22),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () {},
                  child: Icon(Icons.camera_alt_outlined,
                      color: AppColors.text.withOpacity(0.5), size: 22),
                ),
                const SizedBox(width: 10),

                // Text input
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.bg,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                          color: AppColors.text.withOpacity(0.12)),
                    ),
                    child: TextField(
                      controller: _ctrl,
                      style: GoogleFonts.poppins(
                          fontSize: 14, color: AppColors.text),
                      textCapitalization: TextCapitalization.sentences,
                      maxLines: 4,
                      minLines: 1,
                      decoration: InputDecoration(
                        hintText: 'Aa',
                        hintStyle: GoogleFonts.poppins(
                            fontSize: 14,
                            color: AppColors.text.withOpacity(0.3)),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // Send button
                GestureDetector(
                  onTap: _send,
                  child: Container(
                    width: 38, height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.send_rounded,
                        color: AppColors.bg, size: 18),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Message bubble
// ─────────────────────────────────────────────────────────────
class _MessageBubble extends StatelessWidget {
  final Message message;
  final bool isMe;
  final bool showTime;

  const _MessageBubble({
    required this.message,
    required this.isMe,
    required this.showTime,
  });

  String _fmt(DateTime t) {
    final hour = t.hour;
    final h = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    final m = t.minute.toString().padLeft(2, '0');
    final p = hour < 12 ? 'AM' : 'PM';
    return '$h:$m $p';
  }

  String _statusLabel(MessageStatus s) {
    switch (s) {
      case MessageStatus.sending:   return 'Sending...';
      case MessageStatus.sent:      return 'Sent';
      case MessageStatus.delivered: return 'Delivered';
      case MessageStatus.seen:      return 'Seen';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment:
            isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment:
                isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!isMe) ...[
                _Avatar(seed: message.senderUsername, size: 28),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isMe
                        ? AppColors.accent.withOpacity(0.9)
                        : AppColors.bgMid,
                    borderRadius: BorderRadius.only(
                      topLeft:     const Radius.circular(18),
                      topRight:    const Radius.circular(18),
                      bottomLeft:  Radius.circular(isMe ? 18 : 4),
                      bottomRight: Radius.circular(isMe ? 4 : 18),
                    ),
                    border: isMe
                        ? null
                        : Border.all(
                            color: AppColors.text.withOpacity(0.08)),
                  ),
                  child: Text(
                    message.text,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      color: isMe ? AppColors.bg : AppColors.text,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (showTime) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisAlignment:
                    isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
                children: [
                  Text(
                    isMe
                        ? '${_fmt(message.timestamp)} · ${_statusLabel(message.status)}'
                        : _fmt(message.timestamp),
                    style: GoogleFonts.poppins(
                      fontSize: 10,
                      color: AppColors.text.withOpacity(0.35),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Avatar
// ─────────────────────────────────────────────────────────────
class _Avatar extends StatelessWidget {
  final String seed;
  final double size;
  const _Avatar({required this.seed, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size, height: size,
      decoration: BoxDecoration(
        color: AppColors.accent.withOpacity(0.15),
        shape: BoxShape.circle,
        border:
            Border.all(color: AppColors.accent.withOpacity(0.3), width: 1.5),
      ),
      child: Center(
        child: Text(
          seed.isNotEmpty ? seed[0].toUpperCase() : '?',
          style: GoogleFonts.poppins(
            fontSize: size * 0.38,
            fontWeight: FontWeight.bold,
            color: AppColors.accent,
          ),
        ),
      ),
    );
  }
}