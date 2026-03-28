import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'dart:io';
import 'dart:developer' as developer;

class FeedbackService {
  static const String _baseUrl =
      'https://api.kitech.example/feedback/submit'; // Mock endpoint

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

      // In a real app, we'd do:
      // final response = await http.post(
      //   Uri.parse(_baseUrl),
      //   headers: {'Content-Type': 'application/json'},
      //   body: jsonEncode(payload),
      // );
      // return response.statusCode == 200;

      // Mock success
      await Future.delayed(const Duration(seconds: 1));
      return true;
    } catch (e) {
      developer.log('Error submitting feedback: $e');
      return false;
    }
  }
}
