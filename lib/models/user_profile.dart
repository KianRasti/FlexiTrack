class UserProfile {
  final String id;
  final String? email;
  final String? displayName;
  final String? fullName;
  final String? username;
  final String? avatarUrl;
  final int streakCount;
  final DateTime? lastActiveDate;
  final bool isPro;
  final int freeAnalysesUsed;
  final DateTime lastAnalysisReset;
  final Map<String, dynamic>? avatarState;
  final DateTime? proStartedDate;
  final DateTime? nextPaymentDueDate;
  final DateTime? proEndDate;

  // ── Gamification ──────────────────────────────────────────────
  final int coins;

  /// ID of the cosmetic icon the user has equipped (for future shop use).
  final String equippedIconId;

  /// Aggregate trophy count earned via goals
  final int trophyCount;

  UserProfile({
    required this.id,
    this.email,
    this.displayName,
    this.fullName,
    this.username,
    this.avatarUrl,
    this.streakCount = 0,
    this.lastActiveDate,
    this.isPro = false,
    this.freeAnalysesUsed = 0,
    required this.lastAnalysisReset,
    this.avatarState,
    this.proStartedDate,
    this.nextPaymentDueDate,
    this.proEndDate,
    this.coins = 0,
    this.equippedIconId = 'default_user_icon',
    this.trophyCount = 0,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      email: json['email'] as String?,
      displayName: (json['display_name'] ?? json['full_name']) as String?,
      fullName: json['full_name'] as String?,
      username: json['username'] as String?,
      avatarUrl: json['avatar_url'] as String?,
      streakCount: json['streak_count'] as int? ?? 0,
      lastActiveDate: json['last_active_date'] != null 
          ? DateTime.parse(json['last_active_date']) 
          : null,
      isPro: json['is_pro'] ?? false,
      freeAnalysesUsed: json['free_analyses_used'] ?? 0,
      lastAnalysisReset: json['last_analysis_reset'] != null
          ? DateTime.parse(json['last_analysis_reset'])
          : DateTime.now(),
      avatarState: json['avatar_state'] as Map<String, dynamic>?,
      proStartedDate: json['pro_started_date'] != null 
          ? DateTime.parse(json['pro_started_date']) 
          : null,
      nextPaymentDueDate: json['next_payment_due_date'] != null 
          ? DateTime.parse(json['next_payment_due_date']) 
          : null,
      proEndDate: json['pro_end_date'] != null 
          ? DateTime.parse(json['pro_end_date']) 
          : null,
      coins: (json['coins'] as int?) ?? 0,
      equippedIconId: (json['equipped_icon_id'] as String?) ?? 'default_user_icon',
      trophyCount: (json['trophy_count'] as int?) ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'display_name': displayName,
      'full_name': fullName,
      'username': username,
      'avatar_url': avatarUrl,
      'streak_count': streakCount,
      'last_active_date': lastActiveDate?.toIso8601String(),
      'is_pro': isPro,
      'free_analyses_used': freeAnalysesUsed,
      'last_analysis_reset': lastAnalysisReset.toIso8601String(),
      'avatar_state': avatarState,
      'pro_started_date': proStartedDate?.toIso8601String(),
      'next_payment_due_date': nextPaymentDueDate?.toIso8601String(),
      'pro_end_date': proEndDate?.toIso8601String(),
      'coins': coins,
      'equipped_icon_id': equippedIconId,
      'trophy_count': trophyCount,
    };
  }

  UserProfile copyWith({
    String? id,
    String? email,
    String? displayName,
    String? fullName,
    String? username,
    String? avatarUrl,
    int? streakCount,
    DateTime? lastActiveDate,
    bool? isPro,
    int? freeAnalysesUsed,
    DateTime? lastAnalysisReset,
    Map<String, dynamic>? avatarState,
    DateTime? proStartedDate,
    DateTime? nextPaymentDueDate,
    DateTime? proEndDate,
    int? coins,
    String? equippedIconId,
    int? trophyCount,
  }) {
    return UserProfile(
      id: id ?? this.id,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      fullName: fullName ?? this.fullName,
      username: username ?? this.username,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      streakCount: streakCount ?? this.streakCount,
      lastActiveDate: lastActiveDate ?? this.lastActiveDate,
      isPro: isPro ?? this.isPro,
      freeAnalysesUsed: freeAnalysesUsed ?? this.freeAnalysesUsed,
      lastAnalysisReset: lastAnalysisReset ?? this.lastAnalysisReset,
      avatarState: avatarState ?? this.avatarState,
      proStartedDate: proStartedDate ?? this.proStartedDate,
      nextPaymentDueDate: nextPaymentDueDate ?? this.nextPaymentDueDate,
      proEndDate: proEndDate ?? this.proEndDate,
      coins: coins ?? this.coins,
      equippedIconId: equippedIconId ?? this.equippedIconId,
      trophyCount: trophyCount ?? this.trophyCount,
    );
  }

  bool get hasFreeAnalysesLeft => freeAnalysesUsed < 5;
}
