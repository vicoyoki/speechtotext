
import 'package:google_generative_ai/google_generative_ai.dart';

class GeminiApi {
  // TODO: Ganti dengan API Key Gemini Anda
  static const String _apiKey = 'AIzaSyBnbJvVGkTTMvjb_WQliusAUXthQM2lDUE';

  Future<String> summarizeText(String transcript) async {
    if (_apiKey == 'YOUR_GEMINI_API_KEY') {
      return "Tidak ada ringkasan. Harap konfigurasikan Gemini API Key.";
    }

    try {
      final model = GenerativeModel(model: 'gemini-pro', apiKey: _apiKey);
      final prompt = "Buatkan ringkasan dari transkrip meeting berikut dalam beberapa poin penting:\n\n---\n$transcript\n---";
      
      final content = [Content.text(prompt)];
      final response = await model.generateContent(content);

      return response.text ?? "Gagal membuat ringkasan.";
    } catch (e) {
      print("Error summarizing text: $e");
      return "Terjadi kesalahan saat membuat ringkasan.";
    }
  }
}
