import 'package:flutter/services.dart';
import 'package:google_generative_ai/google_generative_ai.dart';

class GeminiService {
  GenerativeModel? _model;
  String? _prompt;

  Future<void> init(String apiKey, {String? modelName}) async {
    _prompt = await rootBundle.loadString('assets/shared/prompt.txt');
    
    // Auto-correct common API key typos (AIzaSy is standard)
    // Sometimes 'I' is mistyped as 'l' resulting in 'AlzaSy'
    String correctedKey = apiKey;
    if (apiKey.startsWith('AlzaSy')) {
      correctedKey = apiKey.replaceFirst('AlzaSy', 'AIzaSy');
      print('FIX: Corrected API Key typo: "AlzaSy" -> "AIzaSy"');
    } else if (apiKey.startsWith('Alza')) {
      print('WARNING: API Key seems to start with "Alza" instead of "AIza". This might be a typo.');
    }
    
    final selectedModel = modelName ?? 'gemini-1.5-flash';
    print('Initializing Gemini with model: $selectedModel');
    _model = GenerativeModel(
      model: selectedModel,
      apiKey: correctedKey,
    );
  }

  Future<String> classifyIntent(String message) async {
    if (_model == null || _prompt == null) return 'unknown';

    final content = [
      Content.text(_prompt!),
      Content.text('User message: $message'),
    ];

    try {
      final response = await _model!.generateContent(content);
      return response.text?.trim().toLowerCase() ?? 'unknown';
    } catch (e) {
      print('Error classifying intent: $e');
      return 'unknown';
    }
  }

  Future<String> generateChatResponse(String message) async {
    if (_model == null) return "I'm sorry, I'm having trouble connecting right now.";

    final content = [
      Content.text("You are a helpful and friendly college assistant. Respond naturally to the user message: $message"),
    ];

    try {
      final response = await _model!.generateContent(content);
      return response.text?.trim() ?? "I'm not sure how to respond to that.";
    } catch (e) {
      print('Error generating chat response: $e');
      return "I'm sorry, I encountered an error while thinking.";
    }
  }

  // Generate intelligent response using RAG (Retrieval Augmented Generation)
  Future<String> generateIntelligentResponse(
    String userMessage,
    Map<String, dynamic> collegeData,
    List<Map<String, dynamic>> conversationHistory,
  ) async {
    if (_model == null) {
      return "I'm sorry, I'm having trouble connecting right now.";
    }

    try {
      // Build context from database
      String context = "You are a helpful and friendly college AI assistant. Use the following information from the college database to answer questions accurately and naturally.\n\n";
      
      // Add all college data as context
      if (collegeData.isNotEmpty) {
        context += "COLLEGE DATABASE INFORMATION:\n";
        collegeData.forEach((key, value) {
          final description = value['description'] ?? '';
          final response = value['response'] ?? '';
          context += "\nTopic: $key\n";
          if (description.isNotEmpty) {
            context += "Description: $description\n";
          }
          if (response.isNotEmpty) {
            context += "Information: $response\n";
          }
        });
        context += "\n";
      }

      // Add conversation history for context
      if (conversationHistory.isNotEmpty) {
        context += "RECENT CONVERSATION HISTORY:\n";
        for (var msg in conversationHistory) {
          final role = msg['isUser'] == true ? 'User' : 'Assistant';
          context += "$role: ${msg['text']}\n";
        }
        context += "\n";
      }

      // Instructions for the AI
      context += """INSTRUCTIONS:
- Answer questions based on the college database information provided above
- If the information is available in the database, provide accurate and detailed answers
- If the question is similar to information in the database (e.g., "timetable" vs "class schedule", "fees" vs "fee payment"), use the relevant information
- Be conversational, friendly, and helpful
- If the information is not in the database, politely say you don't have that information but can help with other college-related questions
- Use natural language, not just copy-paste from the database
- If asked about multiple topics, address all of them

Current user question: $userMessage

Provide a helpful, accurate response based on the database information:""";

      final content = [Content.text(context)];

      final response = await _model!.generateContent(content);
      return response.text?.trim() ?? "I'm not sure how to respond to that.";
    } catch (e) {
      print('Error generating intelligent response: $e');
      return "I'm sorry, I encountered an error while thinking. Please try again. (Technical error: $e)";
    }
  }
}
