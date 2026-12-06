import 'dart:developer' as developer;
import 'package:shared_preferences/shared_preferences.dart';

class AgentSettingsService {
  static final AgentSettingsService instance = AgentSettingsService._internal();
  AgentSettingsService._internal();

  static const String _keyCanEditTrackers = 'flexiagent_perm_edit_trackers';
  static const String _keyCanDeleteTrackers = 'flexiagent_perm_delete_trackers';
  static const String _keyCanDuplicateTrackers = 'flexiagent_perm_duplicate_trackers';
  static const String _keyCanAccessLogs = 'flexiagent_perm_access_logs';

  bool _canEditTrackers = true;
  bool _canDeleteTrackers = false;
  bool _canDuplicateTrackers = true;
  bool _canAccessLogs = true;

  bool _isLoaded = false;

  bool get canEditTrackers => _canEditTrackers;
  bool get canDeleteTrackers => _canDeleteTrackers;
  bool get canDuplicateTrackers => _canDuplicateTrackers;
  bool get canAccessLogs => _canAccessLogs;

  Future<void> init() async {
    if (_isLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _canEditTrackers = prefs.getBool(_keyCanEditTrackers) ?? true;
      _canDeleteTrackers = prefs.getBool(_keyCanDeleteTrackers) ?? false;
      _canDuplicateTrackers = prefs.getBool(_keyCanDuplicateTrackers) ?? true;
      _canAccessLogs = prefs.getBool(_keyCanAccessLogs) ?? true;
      _isLoaded = true;
    } catch (e) {
      developer.log('Error initializing AgentSettingsService: $e', name: 'AgentSettingsService');
      _isLoaded = true;
    }
  }

  Future<void> setCanEditTrackers(bool value) async {
    _canEditTrackers = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyCanEditTrackers, value);
  }

  Future<void> setCanDeleteTrackers(bool value) async {
    _canDeleteTrackers = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyCanDeleteTrackers, value);
  }

  Future<void> setCanDuplicateTrackers(bool value) async {
    _canDuplicateTrackers = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyCanDuplicateTrackers, value);
  }

  Future<void> setCanAccessLogs(bool value) async {
    _canAccessLogs = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyCanAccessLogs, value);
  }

  Future<void> resetToDefaults() async {
    await setCanEditTrackers(true);
    await setCanDeleteTrackers(false);
    await setCanDuplicateTrackers(true);
    await setCanAccessLogs(true);
  }

  /// Formats current permissions into system instructions for LLM prompt context.
  String getPermissionsPromptBlock() {
    return '''
### AGENT PERMISSIONS CONFIGURED BY USER:
- Access Log History: ${_canAccessLogs ? 'ALLOWED' : 'RESTRICTED'}
- Edit Existing Trackers: ${_canEditTrackers ? 'ALLOWED' : 'RESTRICTED'}
- Delete / Remove Trackers: ${_canDeleteTrackers ? 'ALLOWED' : 'RESTRICTED'}
- Duplicate Trackers: ${_canDuplicateTrackers ? 'ALLOWED' : 'RESTRICTED'}

STRICT RULES ON RESTRICTED PERMISSIONS:
${!_canAccessLogs ? '- Log history access is RESTRICTED by user. Do not pretend to see logs or invent statistics. Politely remind the user if they ask about historical trends that logging access is turned off in Agent Settings.\n' : ''}${!_canEditTrackers ? '- Edit existing trackers is RESTRICTED. You cannot propose modifying existing trackers.\n' : ''}${!_canDeleteTrackers ? '- Delete / remove trackers is RESTRICTED. If the user asks to delete a tracker, explain that the delete permission is currently disabled in their Agent Settings.\n' : ''}${!_canDuplicateTrackers ? '- Duplicate trackers is RESTRICTED. You cannot propose duplicating existing trackers.\n' : ''}''';
  }
}
