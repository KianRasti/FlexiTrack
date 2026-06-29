import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:io';
import 'dart:developer' as developer;

class FeedbackService {
  Future<bool> submitFeedback({
    required String category,
    required String message,
    required int submissionNumber,
    String? email,
  }) async {
    try {
      final storage = const FlutterSecureStorage();
      final kitechId = await storage.read(key: 'kitech_id') ?? 'unknown';
      final packageInfo = await PackageInfo.fromPlatform();

      final payload = {
        "header": {
          "kitech_id": kitechId,
          "email": email,
          "app_version": "${packageInfo.version}+${packageInfo.buildNumber}",
        },
        "feedback_content": {
          "category": category,
          "message": message,
          "submission_number": submissionNumber,
        },
        "device_metadata": {
          "device_model": Platform.localHostname, // Simplified for MVP
          "os_version": Platform.operatingSystemVersion,
        },
      };

      developer.log('Submitting feedback: ${jsonEncode(payload)}');

      // Submit feedback to Supabase app_feedback table
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        await Supabase.instance.client.from('app_feedback').insert({
          'user_id': user.id,
          'category': category,
          'message': message,
          'submitted_at': DateTime.now().toIso8601String(),
        });
      }

      return true;
    } catch (e) {
      developer.log('Error submitting feedback: $e');
      return false;
    }
  }
}
