import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'api_key_provider.dart';
import 'model_provider.dart';

class AiService {
  final String? apiKey;
  final String modelName;

  AiService(this.apiKey, {this.modelName = kDefaultModelId});

  /// Validates and normalizes AI-extracted expense items so malformed numbers,
  /// zero/negative values, or invented categories never corrupt SQLite.
  static List<Map<String, dynamic>> sanitizeParsedItems(
    List<dynamic> rawList,
    List<String> allowedCategories,
  ) {
    final fallbackCategory = allowedCategories.contains('Others')
        ? 'Others'
        : (allowedCategories.isNotEmpty ? allowedCategories.first : 'Others');
    final lowerToCanonical = {
      for (final c in allowedCategories) c.trim().toLowerCase(): c,
    };

    final sanitized = <Map<String, dynamic>>[];
    for (final raw in rawList) {
      if (raw is! Map) continue;

      final note = (raw['extractedNote'] ?? '').toString().trim();
      final rawAmount = raw['amount'];
      final amount = rawAmount is num
          ? rawAmount.toDouble()
          : double.tryParse(rawAmount?.toString().replaceAll(',', '') ?? '');
      if (amount == null || !amount.isFinite || amount <= 0) continue;

      final rawQty = raw['quantity'];
      final parsedQty = rawQty is num
          ? rawQty.round()
          : int.tryParse(rawQty?.toString() ?? '') ?? 1;
      final quantity = parsedQty < 1 ? 1 : parsedQty;

      final rawCat = (raw['category'] ?? '').toString().trim().toLowerCase();
      final category = lowerToCanonical[rawCat] ?? fallbackCategory;

      sanitized.add({
        'extractedNote': note.isEmpty ? category : note,
        'amount': amount,
        'category': category,
        'quantity': quantity,
      });
    }

    return sanitized;
  }

  // returns a List of Maps!
  Future<List<Map<String, dynamic>>?> parseNoteToExpenses(
    String note,
    List<String> categories,
  ) async {
    if (apiKey == null || apiKey!.isEmpty) return null;

    final categoriesString = categories.join(', ');

    final model = GenerativeModel(
      model: modelName,
      apiKey: apiKey!,
      systemInstruction: Content.system('''
        You are a financial parser for BirrNote.
        Extract a LIST of expenses from the user's note.
        
        RULES:
        1. If the user lists multiple items with distinct prices (e.g., "Gas 200, Food 100"), return multiple objects.
        2. If the user lists multiple items but only ONE total price (e.g., "Gas and food 500"), return ONE object.
        3. For 'extractedNote', write a short, clean name for the item.
        4. If currency is not specified, assume Ethiopian Birr (ETB).
        5. You MUST classify each item into EXACTLY ONE of these categories: [$categoriesString]. 
           Do not make up new categories outside of this list!
      '''),
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        responseSchema: Schema.array(
          items: Schema.object(
            properties: {
              'extractedNote': Schema.string(
                description: 'A short, clean name for this specific expense.',
              ),
              'amount': Schema.number(description: 'The total cost.'),
              'category': Schema.string(
                description: 'The category. Must be one of: $categoriesString',
              ),
              'quantity': Schema.integer(
                description: 'Number of items. Default to 1.',
              ),
            },
            requiredProperties: [
              'extractedNote',
              'amount',
              'category',
              'quantity',
            ],
          ),
        ),
      ),
    );

    try {
      final response = await model
          .generateContent([Content.text(note)])
          .timeout(const Duration(seconds: 25));

      if (response.text != null) {
        final List<dynamic> decodedList = jsonDecode(response.text!);
        final sanitized = sanitizeParsedItems(decodedList, categories);
        return sanitized.isNotEmpty ? sanitized : null;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('AI Parsing Error (${e.runtimeType})');
      }
      return null;
    }
    return null;
  }

  // The Financial Advisor Chat Method
  Future<String> askAdvisor(
    List<Map<String, String>> chatHistory,
    String financialContext,
  ) async {
    if (apiKey == null || apiKey!.isEmpty) {
      return "Please add your Gemini API Key in Settings first!";
    }

    final model = GenerativeModel(
      model: modelName,
      apiKey: apiKey!,
      systemInstruction: Content.system('''
        You are a friendly, professional financial advisor for the BirrNote app.
        The user is asking you for financial advice. 
        
        Here is the user's current spending summary:
        $financialContext
        
        RULES:
        1. Base your advice STRICTLY on the spending summary provided above.
        2. Keep your answers concise, practical, and conversational.
        3. Do not use markdown formatting heavily.
        4. If they ask something unrelated to finance, politely steer them back to their budget.
      '''),
    );

    try {
      final List<Content> geminiHistory = [];
      String newestMessage = "";

      final filteredList = chatHistory
          .where((msg) => msg['role'] == 'user' || msg['role'] == 'ai')
          .toList();

      final truncatedList = filteredList.length > 10
          ? filteredList.sublist(filteredList.length - 10)
          : filteredList;

      if (truncatedList.isNotEmpty) {
        newestMessage = truncatedList.last['text'] ?? '';

        for (int i = 0; i < truncatedList.length - 1; i++) {
          final msg = truncatedList[i];
          if (msg['role'] == 'user') {
            geminiHistory.add(Content.text(msg['text'] ?? ''));
          } else if (msg['role'] == 'ai') {
            geminiHistory.add(Content.model([TextPart(msg['text'] ?? '')]));
          }
        }
      }

      final chat = model.startChat(history: geminiHistory);
      final response = await chat
          .sendMessage(Content.text(newestMessage))
          .timeout(const Duration(seconds: 30));
      return response.text ?? "I'm sorry, I couldn't process that right now.";
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Advisor AI Error (${e.runtimeType})');
      }
      return "Looks like you're offline or there was an error connecting to the AI.";
    }
  }
}

final aiServiceProvider = Provider<AiService>((ref) {
  final apiKey = ref.watch(apiKeyProvider);
  final modelName = ref.watch(selectedModelProvider);
  return AiService(apiKey, modelName: modelName);
});
