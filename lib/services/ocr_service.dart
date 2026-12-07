import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../logic/name_extractor.dart';

/// On-device Chinese text recognition. No network and no API key.
class OcrService {
  Future<String?> recognizeName(String imagePath) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.chinese);
    try {
      final recognized = await recognizer.processImage(InputImage.fromFilePath(imagePath));
      final lines = <OcrLine>[];
      for (final block in recognized.blocks) {
        for (final line in block.lines) {
          lines.add(OcrLine(line.text, boxHeight: line.boundingBox.height));
        }
      }
      return extractProductName(lines);
    } finally {
      await recognizer.close();
    }
  }
}
