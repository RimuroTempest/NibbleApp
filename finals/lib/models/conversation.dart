class Conversation {
  final String id;
  final String otherUserId;
  final String otherUsername;
  final String otherAvatarSeed;
  final String lastMessage;
  final DateTime lastMessageTime;
  final bool isSeen;
  final bool isDelivered;
  final bool isFromMe;

  const Conversation({
    required this.id,
    required this.otherUserId,
    required this.otherUsername,
    required this.otherAvatarSeed,
    required this.lastMessage,
    required this.lastMessageTime,
    this.isSeen = false,
    this.isDelivered = false,
    this.isFromMe = false,
  });

  Conversation copyWith({
    String? lastMessage,
    DateTime? lastMessageTime,
    bool? isSeen,
    bool? isDelivered,
    bool? isFromMe,
  }) {
    return Conversation(
      id:                id,
      otherUserId:       otherUserId,
      otherUsername:     otherUsername,
      otherAvatarSeed:   otherAvatarSeed,
      lastMessage:       lastMessage       ?? this.lastMessage,
      lastMessageTime:   lastMessageTime   ?? this.lastMessageTime,
      isSeen:            isSeen            ?? this.isSeen,
      isDelivered:       isDelivered       ?? this.isDelivered,
      isFromMe:          isFromMe          ?? this.isFromMe,
    );
  }

  Map<String, dynamic> toJson() => {
    'id':              id,
    'otherUserId':     otherUserId,
    'otherUsername':   otherUsername,
    'otherAvatarSeed': otherAvatarSeed,
    'lastMessage':     lastMessage,
    'lastMessageTime': lastMessageTime.toIso8601String(),
    'isSeen':          isSeen,
    'isDelivered':     isDelivered,
    'isFromMe':        isFromMe,
  };

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
    id:              j['id'] as String,
    otherUserId:     j['otherUserId'] as String,
    otherUsername:   j['otherUsername'] as String,
    otherAvatarSeed: j['otherAvatarSeed'] as String? ?? 'bunny',
    lastMessage:     j['lastMessage'] as String,
    lastMessageTime: DateTime.parse(j['lastMessageTime'] as String),
    isSeen:          j['isSeen'] as bool? ?? false,
    isDelivered:     j['isDelivered'] as bool? ?? false,
    isFromMe:        j['isFromMe'] as bool? ?? false,
  );
}