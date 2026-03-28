import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import '../providers/app_state.dart';
import '../utils/theme.dart';
import '../widgets/limit_reached_modal.dart';
import '../widgets/feedback_modal.dart';
import '../services/telemetry_service.dart'; // Added Telemetry import
import 'settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({Key? key}) : super(key: key);

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _isEditing = false;
  late TextEditingController _nameController;
  late TextEditingController _statusController;
  late String _currentAvatar;
  late ImagePicker _picker;

  final List<String> _defaultAvatars = [
    "assets/images/avatars/avatar_1.png",
    "assets/images/avatars/avatar_2.png",
    "assets/images/avatars/avatar_3.png",
    "assets/images/avatars/avatar_4.png",
    "assets/images/avatars/avatar_5.png",
    "assets/images/avatars/avatar_6.png",
    "assets/images/avatars/avatar_7.png",
    "assets/images/avatars/avatar_8.png",
  ];

  @override
  void initState() {
    super.initState();
    final appState = Provider.of<AppState>(context, listen: false);
    _nameController = TextEditingController(text: appState.userName);
    _statusController = TextEditingController(text: appState.userStatus);
    _currentAvatar = appState.userAvatar;
    _picker = ImagePicker();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _statusController.dispose();
    super.dispose();
  }

  Future<void> _pickCustomImage() async {
    try {
      final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
      if (image != null) {
        setState(() {
          _currentAvatar = image.path;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to pick image: $e')));
      }
    }
  }

  void _handleSave(AppState appState) {
    appState.updateProfile(
      newUserName: _nameController.text,
      newUserStatus: _statusController.text,
      newUserAvatar: _currentAvatar,
    );
    setState(() {
      _isEditing = false;
    });
  }

  int _calculateStreak(AppState appState) {
    if (appState.recentEntries.isEmpty) return 0;

    final dates = appState.recentEntries.map((e) => e.createdAt).toList();
    dates.sort((a, b) => b.compareTo(a));

    int streak = 0;
    DateTime now = DateTime.now();
    DateTime today = DateTime(now.year, now.month, now.day);
    DateTime yesterday = today.subtract(const Duration(days: 1));

    final uniqueDates = dates
        .map((d) => '${d.year}-${d.month}-${d.day}')
        .toSet();

    DateTime checkDate;
    if (uniqueDates.contains('${today.year}-${today.month}-${today.day}')) {
      checkDate = today;
    } else if (uniqueDates.contains(
      '${yesterday.year}-${yesterday.month}-${yesterday.day}',
    )) {
      checkDate = yesterday;
    } else {
      return 0;
    }

    while (true) {
      if (uniqueDates.contains(
        '${checkDate.year}-${checkDate.month}-${checkDate.day}',
      )) {
        streak++;
        checkDate = checkDate.subtract(const Duration(days: 1));
      } else {
        break;
      }
    }

    return streak;
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final int streak = _calculateStreak(appState);
    final int trackerCount = appState.trackers.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Profile',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
        ),
        actions: [
          if (!_isEditing)
            IconButton(
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (context) => const FeedbackModal(),
                );
              },
              icon: const Icon(
                Icons.feedback_outlined,
                color: AppTheme.primary,
              ),
              tooltip: 'Send Feedback',
            ),
          TextButton(
            onPressed: () {
              if (_isEditing) {
                _handleSave(appState);
              } else {
                setState(() => _isEditing = true);
              }
            },
            child: Text(
              _isEditing ? 'Save' : 'Edit',
              style: const TextStyle(
                color: AppTheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        children: [
          Column(
            children: [
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark ? Colors.grey[800]! : Colors.white,
                    width: 4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: Container(
                    color: isDark ? Colors.grey[800] : Colors.grey[200],
                    child: _currentAvatar.startsWith('assets/')
                        ? Image.asset(_currentAvatar, fit: BoxFit.cover)
                        : _currentAvatar.isNotEmpty &&
                              File(_currentAvatar).existsSync()
                        ? Image.file(File(_currentAvatar), fit: BoxFit.cover)
                        : const Icon(
                            Icons.person,
                            size: 60,
                            color: Colors.grey,
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              if (_isEditing) ...[
                TextField(
                  controller: _nameController,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Display Name',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: isDark ? AppTheme.surfaceDark : Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _statusController,
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    labelText: 'Status',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: isDark ? AppTheme.surfaceDark : Colors.white,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Or choose an avatar:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: _defaultAvatars.map((url) {
                    final selected = _currentAvatar == url;
                    return GestureDetector(
                      onTap: () => setState(() => _currentAvatar = url),
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected
                                ? AppTheme.primary
                                : Colors.transparent,
                            width: 2,
                          ),
                          color: isDark ? Colors.grey[800] : Colors.grey[200],
                        ),
                        child: ClipOval(
                          child: Image.asset(url, fit: BoxFit.cover),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _pickCustomImage,
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Choose Custom Photo'),
                ),
              ] else ...[
                Text(
                  appState.userName,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  appState.userStatus,
                  style: TextStyle(
                    fontSize: 16,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 32),

          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  decoration: BoxDecoration(
                    color: isDark ? AppTheme.surfaceDark : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.list_alt,
                        color: AppTheme.primary,
                        size: 32,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '$trackerCount',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Active Trackers',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                          color: isDark ? Colors.grey[500] : Colors.grey[500],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  decoration: BoxDecoration(
                    color: isDark ? AppTheme.surfaceDark : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.local_fire_department,
                        color: Colors.green,
                        size: 32,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '$streak',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Day Streak',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                          color: isDark ? Colors.grey[500] : Colors.grey[500],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 32),

          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: appState.hasJoinedWaitlist
                    ? [Colors.amber[700]!, Colors.orange[900]!]
                    : [AppTheme.primary, Colors.indigo],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color:
                      (appState.hasJoinedWaitlist
                              ? Colors.orange
                              : AppTheme.primary)
                          .withOpacity(0.3),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      appState.hasJoinedWaitlist
                          ? Icons.auto_awesome
                          : Icons.workspace_premium,
                      color: Colors.yellow,
                      size: 24,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      appState.hasJoinedWaitlist
                          ? 'Founding Member Status'
                          : 'PromptTrack Pro',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  appState.hasJoinedWaitlist
                      ? 'Welcome to the inner circle! You have secured a 3-Month Royalty Reward for our upcoming Pro launch.'
                      : 'Unlock cloud sync, unlimited AI analysis, and advanced data exports.',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 16),
                if (!appState.hasJoinedWaitlist)
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        showWaitlistInnerCircleModal(context);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppTheme.primary,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      child: const Text(
                        'Join the Founding Members',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  )
                else
                  const Text(
                    'PRO STATUS: PENDING LAUNCH',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),



          Text(
            'Account & Data',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black,
            ),
          ),
          const SizedBox(height: 12),

          _buildActionItem(
            icon: Icons.settings,
            title: 'App Settings',
            subtitle: 'API keys, models, preferences',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              );
            },
            isDark: isDark,
          ),
          const SizedBox(height: 12),
          _buildActionItem(
            icon: Icons.download,
            title: 'Export Data',
            subtitle: 'Download all trackers as JSON',
            onTap: () {
              appState.logHighIntentClick('export_json');
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Export functionality to be implemented'),
                ),
              );
            },
            isDark: isDark,
          ),
          const SizedBox(height: 12),
          _buildActionItem(
            icon: Icons.delete_forever,
            title: 'Delete All Data',
            subtitle: 'Clear database and reset app',
            iconColor: Colors.red,
            titleColor: Colors.red,
            onTap: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Are you sure?'),
                  content: const Text(
                    'This will delete ALL data. It cannot be undone.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text(
                        'Delete All',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                ),
              );
              if (confirm == true) {
                for (var t in appState.trackers) {
                  await appState.deleteTracker(t.id);
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('All data deleted.')),
                  );
                }
              }
            },
            isDark: isDark,
          ),

          const SizedBox(height: 64),
        ],
      ),
    );
  }

  // FIXED: _buildActionItem is now correctly formed and isolated
  Widget _buildActionItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required bool isDark,
    Color iconColor = Colors.grey,
    Color? titleColor,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.surfaceDark : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[800] : Colors.grey[100],
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color:
                          titleColor ?? (isDark ? Colors.white : Colors.black),
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.grey[500],
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: isDark ? Colors.grey[600] : Colors.grey[400],
            ),
          ],
        ),
      ),
    );
  }
}