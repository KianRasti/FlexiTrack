class TrackerAchievement {
  final String id;
  final String trackerId;
  final String userId;
  final String title;
  final String description;
  final int coinReward;
  final int trophyReward;
  final String conditionType; // 'streak', 'log_count', 'accumulated_sum', 'target_value'
  final double targetValue;
  final bool isUnlocked;
  final DateTime? unlockedAt;
  final DateTime? deadline;

  TrackerAchievement({
    required this.id,
    required this.trackerId,
    required this.userId,
    required this.title,
    required this.description,
    required this.coinReward,
    required this.trophyReward,
    required this.conditionType,
    required this.targetValue,
    required this.isUnlocked,
    this.unlockedAt,
    this.deadline,
  });

  factory TrackerAchievement.fromMap(Map<String, dynamic> map) {
    return TrackerAchievement(
      id: map['id']?.toString() ?? '',
      trackerId: map['tracker_id']?.toString() ?? map['trackerId']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? map['userId']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      coinReward: (map['coin_reward'] ?? map['coinReward'] as num?)?.toInt() ?? 0,
      trophyReward: (map['trophy_reward'] ?? map['trophyReward'] as num?)?.toInt() ?? 0,
      conditionType: map['condition_type']?.toString() ?? map['conditionType']?.toString() ?? '',
      targetValue: (map['target_value'] ?? map['targetValue'] as num?)?.toDouble() ?? 0.0,
      isUnlocked: map['is_unlocked'] == true || map['is_unlocked'] == 1,
      unlockedAt: map['unlocked_at'] != null ? DateTime.tryParse(map['unlocked_at'].toString()) : null,
      deadline: map['deadline'] != null ? DateTime.tryParse(map['deadline'].toString()) : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'tracker_id': trackerId,
      'user_id': userId,
      'title': title,
      'description': description,
      'coin_reward': coinReward,
      'trophy_reward': trophyReward,
      'condition_type': conditionType,
      'target_value': targetValue,
      'is_unlocked': isUnlocked ? 1 : 0,
      'unlocked_at': unlockedAt?.toIso8601String(),
      'deadline': deadline?.toIso8601String(),
    };
  }
}
