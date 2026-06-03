// Backend integration — commented out until backend is ready.
// Uncomment and set baseUrl when connecting to your server.

// import 'dart:convert';
// import 'package:http/http.dart' as http;
// import '../models/block_rule.dart';

// class ApiService {
//   static const String baseUrl = 'https://your-backend.example.com/api';
//
//   static Future<List<BlockRule>> getBlockRules(String userId) async {
//     final response = await http
//         .get(
//           Uri.parse('$baseUrl/block-rules/$userId'),
//           headers: {'Content-Type': 'application/json'},
//         )
//         .timeout(const Duration(seconds: 10));
//
//     if (response.statusCode == 200) {
//       final List<dynamic> data = jsonDecode(response.body);
//       return data
//           .map((e) => BlockRule.fromJson(e as Map<String, dynamic>))
//           .toList();
//     }
//     throw Exception('HTTP ${response.statusCode}');
//   }
//
//   static Future<void> reportUsage(
//     String userId,
//     Map<String, int> usageStats,
//   ) async {
//     await http
//         .post(
//           Uri.parse('$baseUrl/usage/$userId'),
//           headers: {'Content-Type': 'application/json'},
//           body: jsonEncode({'usage': usageStats}),
//         )
//         .timeout(const Duration(seconds: 10));
//   }
// }
