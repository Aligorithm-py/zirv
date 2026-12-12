import 'dart:convert';
import 'package:http/http.dart' as http;
import 'app_strings.dart';
import 'supabase_config.dart';

class AiMentorResponse {
  final String replyText;
  final Map<String, dynamic>? generatedPlan;
  final String? providerUsed;

  AiMentorResponse({
    required this.replyText,
    this.generatedPlan,
    this.providerUsed,
  });
}

/// Ada ile konuşma servisi.
/// Yapay zekâ anahtarları uygulamada tutulmaz; istekler Supabase Edge
/// Function'a (`ai-mentor`) gider, anahtarlar orada gizli değişkendir.
class AiMentorService {
  static Future<AiMentorResponse> sendMessage({
    required List<dynamic> chatHistory,
    required AppLanguage language,
    Map<String, dynamic>? currentPlan,
  }) async {
    final bool isTurkish = language == AppLanguage.tr;

    if (!SupabaseConfig.isConfigured) {
      return AiMentorResponse(
        replyText: isTurkish
            ? 'Ada henüz yapılandırılmadı. Lütfen daha sonra tekrar dene.'
            : 'Ada is not configured yet. Please try again later.',
      );
    }

    final trimmedHistory = chatHistory.length > 8
        ? chatHistory.sublist(chatHistory.length - 8)
        : chatHistory;

    final history = trimmedHistory.map((msg) {
      final map = msg as Map<String, dynamic>;
      final rawRole = (map['role'] ?? map['sender'] ?? 'user').toString();
      return {
        'role': rawRole == 'user' ? 'user' : 'model',
        'text': (map['text'] ?? '').toString(),
      };
    }).toList();

    int status = 0;
    try {
      final response = await http
          .post(
            Uri.parse('${SupabaseConfig.url}/functions/v1/ai-mentor'),
            headers: {
              'Content-Type': 'application/json',
              'apikey': SupabaseConfig.anonKey,
              'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
            },
            body: jsonEncode({
              'language': isTurkish ? 'tr' : 'en',
              'history': history,
              'today': _todayIso(),
              if (currentPlan != null) 'current_plan': currentPlan,
            }),
          )
          .timeout(const Duration(seconds: 90));

      status = response.statusCode;
      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        final text = (data['text'] ?? '').toString();
        if (text.trim().isNotEmpty) {
          return _parseResponse(
            text,
            providerUsed: data['provider']?.toString(),
          );
        }
      }
    } catch (_) {
      // Ağ hatası veya zaman aşımı
    }

    return AiMentorResponse(
      replyText: isTurkish
          ? 'Ada şu an yoğun (Kod: $status). Birkaç saniye bekleyip tekrar dener misin?'
          : 'Ada is busy right now (Code: $status). Please wait a few seconds and try again.',
    );
  }

  static String _todayIso() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  static AiMentorResponse _parseResponse(
    String rawText, {
    String? providerUsed,
  }) {
    const startTag = '[PLAN_START]';
    const endTag = '[PLAN_END]';

    final startIndex = rawText.indexOf(startTag);
    final endIndex = rawText.indexOf(endTag);

    if (startIndex != -1 && endIndex != -1 && endIndex > startIndex) {
      final cleanReply = rawText.substring(0, startIndex).trim();
      final jsonPart = rawText
          .substring(startIndex + startTag.length, endIndex)
          .replaceAll('```json', '')
          .replaceAll('```', '')
          .trim();

      try {
        final parsed = jsonDecode(jsonPart) as Map<String, dynamic>;
        return AiMentorResponse(
          replyText: cleanReply,
          generatedPlan: parsed,
          providerUsed: providerUsed,
        );
      } catch (_) {
        return AiMentorResponse(
          replyText: cleanReply,
          providerUsed: providerUsed,
        );
      }
    }

    if (startIndex != -1) {
      return AiMentorResponse(
        replyText: rawText.substring(0, startIndex).trim(),
        providerUsed: providerUsed,
      );
    }

    return AiMentorResponse(
      replyText: rawText.trim(),
      providerUsed: providerUsed,
    );
  }
}
