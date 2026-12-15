import 'package:flutter_test/flutter_test.dart';
import 'package:untisplus/features/school_info/application/school_html.dart';

void main() {
  test('plain message line breaks remain in rendered and plain text', () {
    final document = sanitizeSchoolHtml('Erste Zeile\nZweite Zeile');
    final spans = schoolHtmlToPlainText(document);

    expect(document.body?.querySelector('div'), isNotNull);
    expect(document.body?.querySelectorAll('br'), hasLength(1));
    expect(spans, 'Erste Zeile\nZweite Zeile');
  });
}
