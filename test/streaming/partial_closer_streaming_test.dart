import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:material_ui/material_ui.dart';
import 'package:val_latex_flutter/val_latex_flutter.dart' show Math;

void main() {
  final cases = <String, String>{
    'backtick fence': '```python\nvalue = 42\nprint(value)\n```\n\nDone.',
    'tilde fence': '~~~python\nvalue = 42\nprint(value)\n~~~\n\nDone.',
    'longer fence': '````python\nvalue = 42\nprint(value)\n````\n\nDone.',
    'quoted fence': '> ```python\n> value = 42\n> print(value)\n> ```\n\nDone.',
    'dollar display': r'$$\frac{a+b}{c}=\sqrt{x^2+y^2}$$',
    'multiline dollar display': '\$\$\nx^2 +\n\ny^2\n\$\$',
    'bracket display': r'\[\frac{a+b}{c}=\sqrt{x^2+y^2}\]',
    'parenthesis inline': r'\(\frac{a+b}{c}=\sqrt{x^2+y^2}\)',
  };
  for (final entry in cases.entries) {
    testWidgets('${entry.key}: appending never retracts the layout', (
      tester,
    ) async {
      final key = GlobalKey();
      Widget app(String source, bool streaming) => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 380,
              child: GptMarkdown(
                'Introduction.\n\n$source',
                key: key,
                useDollarSignsForLatex: true,
                animation: GptMarkdownAnimation.fade,
                blockAnimation: GptMarkdownBlockAnimation.fadeIn,
                isStreaming: streaming,
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(app('', true));
      await tester.pumpAndSettle();
      var previous = tester.getSize(find.byKey(key)).height;
      for (var length = 1; length <= entry.value.length; length++) {
        await tester.pumpWidget(app(entry.value.substring(0, length), true));
        await tester.pump(const Duration(milliseconds: 16));
        final height = tester.getSize(find.byKey(key)).height;
        expect(
          height,
          greaterThanOrEqualTo(previous - 2),
          reason: 'prefix $length: ${entry.value.substring(0, length)}',
        );
        previous = height;
      }
      await tester.pumpWidget(app(entry.value, false));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  test('an open fence reveals its body, holding only a possible closer', () {
    for (final marker in ['```', '~~~', '````']) {
      final body = '$marker\nprint(42)\n';
      expect(
        inlineSafeLength('${body}next line is arriving'),
        '${body}next line is arriving'.length,
      );
      for (var n = 1; n < marker.length; n++) {
        expect(inlineSafeLength('$body${marker.substring(0, n)}'), body.length);
      }
      // A marker followed by code is content and must be released immediately.
      final code = '$body${marker.substring(0, 1)}literal';
      expect(inlineSafeLength(code), code.length);
    }
  });

  testWidgets('a split formula closer preserves the rendered formula', (
    tester,
  ) async {
    Widget app(String text) => MaterialApp(
      home: Scaffold(body: GptMarkdown(text, useDollarSignsForLatex: true)),
    );
    await tester.pumpWidget(app('Intro.'));
    for (final text in [r'$$x^2', r'$$x^2$', r'$$x^2$$']) {
      await tester.pumpWidget(app('Intro.\n\n$text'));
      final formula = tester.widget<Math>(find.byType(Math));
      expect(formula.tex.trim(), 'x^2');
    }
    expect(tester.takeException(), isNull);
  });

  test('dollar math stays one live segment across blank lines', () {
    const source = 'Before.\n\n\$\$\nx^2 +\n\ny^2\n\$\$\n\nAfter.';
    final cache = MarkdownSegmentCache();
    for (
      var length = source.indexOf('x^2') + 1;
      length < source.indexOf('After');
      length++
    ) {
      final parts = cache.update(
        source.substring(0, length),
        useDollarSignsForLatex: true,
      );
      expect(parts, hasLength(2));
      expect(parts.last, startsWith(r'$$'));
    }
    // Changing parser rules must invalidate the cached split.
    final parts = cache.update(source, useDollarSignsForLatex: false);
    expect(parts.length, greaterThan(3));
  });

  testWidgets('stopping releases a held fence suffix without losing code', (
    tester,
  ) async {
    const source = '```\nprint(42)\n`';
    Widget app(bool streaming) => MaterialApp(
      home: Scaffold(
        body: GptMarkdown(
          source,
          animation: GptMarkdownAnimation.fade,
          isStreaming: streaming,
        ),
      ),
    );
    await tester.pumpWidget(app(true));
    await tester.pumpAndSettle();
    await tester.pumpWidget(app(false));
    await tester.pumpAndSettle();
    final visible = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((r) => r.text.toPlainText())
        .join();
    expect(visible, contains('print(42)\n`'));
    expect(tester.takeException(), isNull);
  });
}
