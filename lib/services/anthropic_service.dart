import 'dart:convert';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../models/game.dart';
import 'localizer.dart';

class MatchPrediction {
  final String matchId;
  final String summary;
  final int homeWinChance;
  final int drawChance;
  final int awayWinChance;
  final String predictedScore;
  final List<String> keyFactors;
  final String? headToHead;
  final String? formAnalysis;
  final String? injuryImpact;
  final String recommendation;
  final DateTime generatedAt;

  const MatchPrediction({
    required this.matchId,
    required this.summary,
    required this.homeWinChance,
    required this.drawChance,
    required this.awayWinChance,
    required this.predictedScore,
    required this.keyFactors,
    this.headToHead,
    this.formAnalysis,
    this.injuryImpact,
    required this.recommendation,
    required this.generatedAt,
  });
}

class AnthropicService {
  static final AnthropicService _instance = AnthropicService._();
  static AnthropicService get instance => _instance;

  AnthropicService._();

  String get _apiKey => dotenv.env['ANTHROPIC_API_KEY'] ?? '';
  static const String _baseURL = 'https://api.anthropic.com/v1/messages';
  static const String _model = 'claude-haiku-4-5-20251001';

  final http.Client _client = http.Client();

  static const Map<String, String> _langNames = {
    'en': 'English',
    'de': 'German (Deutsch)',
    'it': 'Italian (Italiano)',
    'es': 'Spanish (Español)',
  };

  Future<MatchPrediction?> getPrediction(Game game) async {
    if (_apiKey.isEmpty) return null;

    final langCode = Localizer.instance.lang.toLowerCase();
    final langName = _langNames[langCode] ?? 'English';
    final dateFormatter = DateFormat('EEEE, MMMM d, yyyy \'at\' HH:mm', langCode);
    final formattedDate = dateFormatter.format(game.date);

    final systemPrompt = 'You are a senior football analyst writing for a professional sports platform. '
        'You MUST write ALL text values exclusively in $langName — no exceptions. '
        'Do not use any other language. Every string field in the JSON must be in $langName.';

    final prompt = '''
Analyze: ${game.homeTeam.name} vs ${game.awayTeam.name} | ${game.leagueName} | $formattedDate

Provide sharp, data-driven analysis. Avoid generic phrases like "could go either way". Be specific and assertive. Reference tactical tendencies, key players, and concrete factors. No fluff.

JSON response only (no markdown):
{
    "summary": "2-3 sentences of sharp tactical analysis. What makes this matchup interesting? Who has the edge and why?",
    "homeWinChance": 45,
    "drawChance": 25,
    "awayWinChance": 30,
    "predictedScore": "2-1",
    "keyFactors": ["Specific tactical/form factor", "Key player matchup or absence", "Historical pattern that applies", "Venue/schedule factor"],
    "headToHead": "Recent H2H record with context - who dominates and why",
    "formAnalysis": "Last 5 matches form with specific results if known. Momentum assessment.",
    "injuryImpact": "Key absences and their tactical impact, or null if none significant",
    "recommendation": "Clear prediction with confidence level. What is the smart angle here?"
}

Percentages must total 100. Be decisive.
''';

    try {
      final response = await _client.post(
        Uri.parse(_baseURL),
        headers: {
          'Content-Type': 'application/json',
          'x-api-key': _apiKey,
          'anthropic-version': '2023-06-01',
        },
        body: jsonEncode({
          'model': _model,
          'max_tokens': 1024,
          'system': systemPrompt,
          'messages': [
            {'role': 'user', 'content': prompt}
          ],
        }),
      ).timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final content = data['content'] as List<dynamic>?;
        if (content != null && content.isNotEmpty) {
          final text = (content.first as Map<String, dynamic>)['text'] as String?;
          if (text != null) {
            // Clean the response - remove any markdown code blocks if present
            var cleanedResponse = text
                .replaceAll('```json', '')
                .replaceAll('```', '')
                .trim();

            // Try to parse the JSON response
            try {
              final jsonMatch = RegExp(r'\{[\s\S]*\}').firstMatch(cleanedResponse);
              if (jsonMatch != null) {
                final jsonData = jsonDecode(jsonMatch.group(0)!) as Map<String, dynamic>;
                return MatchPrediction(
                  matchId: game.id,
                  summary: jsonData['summary'] as String? ?? 'Unable to generate prediction',
                  homeWinChance: jsonData['homeWinChance'] as int? ?? 33,
                  drawChance: jsonData['drawChance'] as int? ?? 34,
                  awayWinChance: jsonData['awayWinChance'] as int? ?? 33,
                  predictedScore: jsonData['predictedScore'] as String? ?? '1-1',
                  keyFactors: (jsonData['keyFactors'] as List<dynamic>?)?.cast<String>() ?? [],
                  headToHead: jsonData['headToHead'] as String?,
                  formAnalysis: jsonData['formAnalysis'] as String?,
                  injuryImpact: jsonData['injuryImpact'] as String?,
                  recommendation: jsonData['recommendation'] as String? ?? 'No recommendation available',
                  generatedAt: DateTime.now(),
                );
              }
            } catch (_) {
              // If JSON parsing fails, return basic prediction
              return MatchPrediction(
                matchId: game.id,
                summary: text,
                homeWinChance: 33,
                drawChance: 34,
                awayWinChance: 33,
                predictedScore: '1-1',
                keyFactors: [],
                recommendation: 'Analysis in progress',
                generatedAt: DateTime.now(),
              );
            }
          }
        }
      }
    } catch (e) {
      // Silently fail
    }

    return null;
  }
}
