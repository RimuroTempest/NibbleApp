import 'dart:convert';

enum MessageStatus { sending, sent, delivered, seen }

class Message {
  final String id;
  final String conversationId;
  final String senderId;
  final String senderUsername;
  final String text;
  final DateTime timestamp;
  final MessageStatus status;

  const Message({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.senderUsername,
    required this.text,
    required this.timestamp,
    this.status = MessageStatus.sent,
  });

  Message copyWith({MessageStatus? status}) {
    return Message(
      id:             id,
      conversationId: conversationId,
      senderId:       senderId,
      senderUsername: senderUsername,
      text:           text,
      timestamp:      timestamp,
      status:         status ?? this.status,
    );
  }

  Map<String, dynamic> toJson() => {
    'id':             id,
    'conversationId': conversationId,
    'senderId':       senderId,
    'senderUsername': senderUsername,
    'text':           text,
    'timestamp':      timestamp.toIso8601String(),
    'status':         status.index,
  };

  factory Message.fromJson(Map<String, dynamic> j) => Message(
    id:             j['id'] as String,
    conversationId: j['conversationId'] as String,
    senderId:       j['senderId'] as String,
    senderUsername: j['senderUsername'] as String,
    text:           j['text'] as String,
    timestamp:      DateTime.parse(j['timestamp'] as String),
    status:         MessageStatus.values[(j['status'] as num).toInt()],
  );
}