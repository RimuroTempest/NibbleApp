import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/message.dart';
import '../models/conversation.dart';
import 'auth_store.dart';

String get _kConversations => AuthStore.instance.scopedKey('conversations');
String get _kMessages       => AuthStore.instance.scopedKey('messages');

class ChatStore extends ChangeNotifier {
  ChatStore._();
  static final ChatStore instance = ChatStore._();

  final List<Conversation> _conversations = [];
  final Map<String, List<Message>> _messages = {}; // conversationId → messages

  List<Conversation> get conversations => List.unmodifiable(
      _conversations..sort((a, b) => b.lastMessageTime.compareTo(a.lastMessageTime)));

  List<Message> messagesFor(String conversationId) =>
      List.unmodifiable(_messages[conversationId] ?? []);

  // ── Load ──────────────────────────────────────────────────
  Future<void> load() async {
    if (!AuthStore.instance.isLoggedIn) return;
    final prefs = await SharedPreferences.getInstance();
    try {
      final rawConvs = prefs.getString(_kConversations);
      if (rawConvs != null) {
        final list = jsonDecode(rawConvs) as List;
        _conversations.addAll(list.map((e) =>
            Conversation.fromJson(Map<String, dynamic>.from(e as Map))));
      }
      final rawMsgs = prefs.getString(_kMessages);
      if (rawMsgs != null) {
        final map = jsonDecode(rawMsgs) as Map<String, dynamic>;
        map.forEach((convId, msgs) {
          _messages[convId] = (msgs as List)
              .map((e) => Message.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
        });
      }
    } catch (_) {
      _conversations.clear();
      _messages.clear();
    }
    notifyListeners();
  }

  Future<void> reload() async {
    _conversations.clear();
    _messages.clear();
    await load();
  }

  Future<void> clear() async {
    _conversations.clear();
    _messages.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kConversations);
    await prefs.remove(_kMessages);
    notifyListeners();
  }

  // ── Save ──────────────────────────────────────────────────
  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kConversations,
        jsonEncode(_conversations.map((c) => c.toJson()).toList()));
    await prefs.setString(_kMessages,
        jsonEncode(_messages.map((k, v) =>
            MapEntry(k, v.map((m) => m.toJson()).toList()))));
  }

  // ── Send message ──────────────────────────────────────────
  Future<void> sendMessage({
    required String otherUserId,
    required String otherUsername,
    required String otherAvatarSeed,
    required String text,
  }) async {
    if (text.trim().isEmpty) return;
    final me = AuthStore.instance;
    final convId = _conversationId(me.userId, otherUserId);

    final message = Message(
      id:             '${DateTime.now().millisecondsSinceEpoch}',
      conversationId: convId,
      senderId:       me.userId,
      senderUsername: me.username,
      text:           text.trim(),
      timestamp:      DateTime.now(),
      status:         MessageStatus.delivered,
    );

    // Add message
    _messages.putIfAbsent(convId, () => []).add(message);

    // Upsert conversation
    final existing = _conversations.indexWhere((c) => c.id == convId);
    final conv = Conversation(
      id:              convId,
      otherUserId:     otherUserId,
      otherUsername:   otherUsername,
      otherAvatarSeed: otherAvatarSeed,
      lastMessage:     text.trim(),
      lastMessageTime: message.timestamp,
      isSeen:          false,
      isDelivered:     true,
      isFromMe:        true,
    );

    if (existing >= 0) {
      _conversations[existing] = conv;
    } else {
      _conversations.add(conv);
    }

    notifyListeners();
    await _save();
  }

  // ── Mark seen ─────────────────────────────────────────────
  Future<void> markSeen(String conversationId) async {
    final idx = _conversations.indexWhere((c) => c.id == conversationId);
    if (idx < 0) return;
    _conversations[idx] = _conversations[idx].copyWith(isSeen: true);
    // Mark all messages in this conversation as seen
    final msgs = _messages[conversationId];
    if (msgs != null) {
      _messages[conversationId] = msgs
          .map((m) => m.senderId != AuthStore.instance.userId
              ? m.copyWith(status: MessageStatus.seen)
              : m)
          .toList();
    }
    notifyListeners();
    await _save();
  }

  // ── Start conversation ─────────────────────────────────────
  // Returns the conversation ID
  String startConversation({
    required String otherUserId,
    required String otherUsername,
    required String otherAvatarSeed,
  }) {
    final convId = _conversationId(AuthStore.instance.userId, otherUserId);
    if (!_conversations.any((c) => c.id == convId)) {
      _conversations.add(Conversation(
        id:              convId,
        otherUserId:     otherUserId,
        otherUsername:   otherUsername,
        otherAvatarSeed: otherAvatarSeed,
        lastMessage:     '',
        lastMessageTime: DateTime.now(),
      ));
      notifyListeners();
      _save();
    }
    return convId;
  }

  // ── Helpers ───────────────────────────────────────────────
  // Stable conversation ID — same regardless of who initiated
  String _conversationId(String uid1, String uid2) {
    final sorted = [uid1, uid2]..sort();
    return '${sorted[0]}_${sorted[1]}';
  }

  int get unreadCount => _conversations.where((c) => !c.isSeen && !c.isFromMe).length;
}