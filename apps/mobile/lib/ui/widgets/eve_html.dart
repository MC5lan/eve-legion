import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Renders EVE game text fields that contain HTML-like markup such as
/// `<a href=showinfo:34>`, `<url=showinfo:3581>`, `<font color=...>`,
/// `<color=0xFF...>`, `<b>`, `<i>`, `<u>`, `<br>` and `<p>`.
///
/// Unknown tags are stripped, HTML entities are decoded, and `showinfo` links
/// can invoke [onShowInfo] with the referenced type id. Used for item titles
/// and descriptions so game fields never show raw markup.
class EveHtmlText extends StatefulWidget {
  const EveHtmlText(
    this.text, {
    super.key,
    this.style,
    this.onShowInfo,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final ValueChanged<int>? onShowInfo;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  State<EveHtmlText> createState() => _EveHtmlTextState();
}

class _EveHtmlTextState extends State<EveHtmlText> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final base = (widget.style ?? DefaultTextStyle.of(context).style).copyWith(
      color: widget.style?.color ?? AppColors.text,
      height: widget.style?.height ?? 1.5,
    );
    final spans = _parseHtml(widget.text, base);
    return Text.rich(
      TextSpan(style: base, children: spans),
      maxLines: widget.maxLines,
      overflow: widget.overflow,
      textAlign: widget.textAlign,
    );
  }

  List<InlineSpan> _parseHtml(String input, TextStyle base) {
    final spans = <InlineSpan>[];
    final buffer = StringBuffer();

    TextStyle current = base.copyWith(
      fontWeight: base.fontWeight ?? FontWeight.w400,
      fontStyle: base.fontStyle ?? FontStyle.normal,
      decoration: base.decoration ?? TextDecoration.none,
    );
    int? currentLink;
    final stack = <_HtmlStyleFrame>[];

    void flush() {
      if (buffer.isEmpty) return;
      var text = buffer
          .toString()
          .replaceAll('\r\n', '\n')
          .replaceAll('\r', '\n');
      text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
      if (spans.isEmpty) text = text.replaceFirst(RegExp(r'^\n+'), '');
      if (text.isNotEmpty) {
        TapGestureRecognizer? recognizer;
        final link = currentLink;
        if (link != null && widget.onShowInfo != null) {
          recognizer = TapGestureRecognizer()
            ..onTap = () => widget.onShowInfo?.call(link);
          _recognizers.add(recognizer);
        }
        spans.add(
          TextSpan(
            text: text,
            style: currentLink != null
                ? current.copyWith(
                    color: current.color ?? AppColors.accent,
                    decoration: TextDecoration.underline,
                    decorationColor: AppColors.accent,
                  )
                : current,
            recognizer: recognizer,
          ),
        );
      }
      buffer.clear();
    }

    TextStyle applyState(_HtmlState state) {
      var style = base.copyWith(
        color: state.color ?? base.color,
        fontSize: state.fontSize ?? base.fontSize,
        fontWeight: state.bold
            ? FontWeight.w700
            : (base.fontWeight ?? FontWeight.w400),
        fontStyle: state.italic
            ? FontStyle.italic
            : (base.fontStyle ?? FontStyle.normal),
        decoration: state.underline
            ? TextDecoration.underline
            : TextDecoration.none,
      );
      return style;
    }

    var state = _HtmlState();
    final tagPattern = RegExp(r'<[^>]*>');
    var cursor = 0;
    for (final match in tagPattern.allMatches(input)) {
      if (match.start > cursor) {
        buffer.write(_decodeEntities(input.substring(cursor, match.start)));
      }
      cursor = match.end;
      final raw = match.group(0)!;
      final inner = raw.substring(1, raw.length - 1).trim();
      if (inner.isEmpty || inner.startsWith('!') || inner.startsWith('?')) {
        continue;
      }
      final isClose = inner.startsWith('/');
      final body = isClose ? inner.substring(1).trim() : inner;
      final nameMatch = RegExp(r'^([a-zA-Z]+)').firstMatch(body);
      if (nameMatch == null) {
        // Odd numeric tags in old SDE text (e.g. <18966 au>) carry no style.
        continue;
      }
      final name = nameMatch.group(1)!.toLowerCase();
      final rest = body.substring(nameMatch.end).trim();

      if (isClose) {
        switch (name) {
          case 'p':
          case 'div':
          case 'ul':
          case 'ol':
          case 'tr':
          case 'table':
          case 'h1':
          case 'h2':
          case 'h3':
            buffer.write('\n');
            break;
          case 'td':
          case 'th':
            buffer.write('  ');
            break;
        }
        if (_styledTags.contains(name)) {
          // Pop back to the matching frame, tolerating unbalanced markup.
          for (var i = stack.length - 1; i >= 0; i--) {
            if (stack[i].tag == name) {
              final frame = stack.removeAt(i);
              flush();
              state = frame.previous;
              current = applyState(state);
              currentLink = state.linkId;
              break;
            }
          }
        }
        continue;
      }

      switch (name) {
        case 'br':
        case 'hr':
          buffer.write('\n');
          continue;
        case 'p':
        case 'div':
        case 'ul':
        case 'ol':
        case 'tr':
        case 'table':
        case 'h1':
        case 'h2':
        case 'h3':
          if (buffer.isNotEmpty && !buffer.toString().endsWith('\n')) {
            buffer.write('\n');
          }
          if (name == 'h1' || name == 'h2' || name == 'h3') {
            flush();
            final previous = _HtmlState(
              color: state.color,
              fontSize: state.fontSize,
              bold: state.bold,
              italic: state.italic,
              underline: state.underline,
              linkId: state.linkId,
            );
            stack.add(_HtmlStyleFrame(name, previous));
            state = state.copyWith(bold: true);
            current = applyState(state);
          }
          continue;
        case 'li':
          if (buffer.isNotEmpty && !buffer.toString().endsWith('\n')) {
            buffer.write('\n');
          }
          buffer.write('• ');
          continue;
        case 'td':
        case 'th':
          buffer.write('  ');
          continue;
        case 'img':
          continue;
      }

      if (!_styledTags.contains(name)) continue;
      final next = state.copyWith();
      final attrs = _parseAttributes(rest);
      switch (name) {
        case 'b':
        case 'strong':
          next.bold = true;
          break;
        case 'i':
        case 'em':
          next.italic = true;
          break;
        case 'u':
          next.underline = true;
          break;
        case 'font':
        case 'color':
        case 'span':
          final colorRaw = name == 'color' && !attrs.containsKey('color')
              ? rest
                    .replaceFirst(RegExp(r'^='), '')
                    .replaceAll('"', '')
                    .replaceAll("'", '')
              : attrs['color'];
          final color = _parseColor(colorRaw);
          if (color != null) next.color = color;
          final sizeRaw = attrs['size'];
          if (sizeRaw != null) {
            final size = int.tryParse(sizeRaw.trim());
            if (size != null) {
              final baseFont = base.fontSize ?? 14;
              if (size >= 1 && size <= 7) {
                const factors = <double>[0.75, 0.85, 1.0, 1.1, 1.25, 1.4, 1.6];
                next.fontSize = baseFont * factors[size - 1];
              } else if (size >= 8 && size <= 48) {
                next.fontSize =
                    size.toDouble() * (baseFont / 14.0 > 1.0 ? 1.0 : 1.0);
              }
            }
          }
          break;
        case 'a':
        case 'url':
          final hrefRaw =
              attrs['href'] ??
              (name == 'url' ? rest.replaceFirst(RegExp(r'^='), '') : null) ??
              (attrs.values.isEmpty ? null : attrs.values.first);
          final href = _decodeEntities(
            (hrefRaw ?? '').replaceAll('"', '').replaceAll("'", '').trim(),
          );
          final linkMatch = RegExp(r'showinfo:(\d+)').firstMatch(href);
          if (linkMatch != null) {
            next.linkId = int.tryParse(linkMatch.group(1)!);
          }
          break;
      }
      flush();
      stack.add(_HtmlStyleFrame(name, state));
      state = next;
      current = applyState(state);
      currentLink = state.linkId;
    }
    if (cursor < input.length) {
      buffer.write(_decodeEntities(input.substring(cursor)));
    }
    flush();
    return spans;
  }
}

const _styledTags = <String>{
  'a',
  'url',
  'b',
  'strong',
  'i',
  'em',
  'u',
  'font',
  'color',
  'span',
};

class _HtmlStyleFrame {
  const _HtmlStyleFrame(this.tag, this.previous);

  final String tag;
  final _HtmlState previous;
}

class _HtmlState {
  _HtmlState({
    this.color,
    this.fontSize,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.linkId,
  });

  Color? color;
  double? fontSize;
  bool bold;
  bool italic;
  bool underline;
  int? linkId;

  _HtmlState copyWith({
    Color? color,
    double? fontSize,
    bool? bold,
    bool? italic,
    bool? underline,
    int? linkId,
  }) {
    return _HtmlState(
      color: color ?? this.color,
      fontSize: fontSize ?? this.fontSize,
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      underline: underline ?? this.underline,
      linkId: linkId ?? this.linkId,
    );
  }
}

Map<String, String> _parseAttributes(String rest) {
  final attrs = <String, String>{};
  final pattern = RegExp(
    r'''([a-zA-Z_][\w-]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))''',
  );
  for (final match in pattern.allMatches(rest)) {
    attrs[match.group(1)!.toLowerCase()] =
        match.group(2) ?? match.group(3) ?? match.group(4) ?? '';
  }
  return attrs;
}

const _namedColors = <String, Color>{
  'black': Color(0xFF000000),
  'white': Color(0xFFFFFFFF),
  'red': Color(0xFFFF3B30),
  'green': Color(0xFF34C759),
  'blue': Color(0xFF007AFF),
  'yellow': Color(0xFFFFCC00),
  'cyan': Color(0xFF32ADE6),
  'aqua': Color(0xFF32ADE6),
  'magenta': Color(0xFFFF2D55),
  'fuchsia': Color(0xFFFF2D55),
  'orange': Color(0xFFFF9500),
  'gold': Color(0xFFFFD60A),
  'lime': Color(0xFFA4E000),
  'purple': Color(0xFFAF52DE),
  'pink': Color(0xFFFF2D55),
  'gray': Color(0xFF8E8E93),
  'grey': Color(0xFF8E8E93),
  'silver': Color(0xFFC0C0C0),
};

Color? _parseColor(String? raw) {
  if (raw == null) return null;
  var value = raw.trim().replaceAll('"', '').replaceAll("'", '');
  if (value.isEmpty) return null;
  final named = _namedColors[value.toLowerCase()];
  if (named != null) return _readableColor(named);
  value = value.replaceFirst(RegExp(r'^(#|0x|0X)'), '');
  if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(value)) return null;
  if (value.length == 3) {
    value = value.split('').map((c) => '$c$c').join();
  }
  if (value.length == 6) value = 'FF$value';
  if (value.length == 8) {
    final parsed = int.tryParse(value, radix: 16);
    if (parsed != null) return _readableColor(Color(parsed));
  }
  return null;
}

/// EVE text colors were designed for the dark in-game UI. Light colors such
/// as white or bright yellow become unreadable on white cards, so darken them
/// while keeping the hue and contrast.
Color _readableColor(Color color) {
  final opaque = color.withValues(alpha: 1);
  if (opaque.computeLuminance() <= 0.55) return opaque;
  return Color.lerp(opaque, AppColors.text, 0.58)!;
}

String _decodeEntities(String text) {
  return text.replaceAllMapped(
    RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);'),
    (match) {
      final code = match.group(1)!;
      if (code.startsWith('#x') || code.startsWith('#X')) {
        final value = int.tryParse(code.substring(2), radix: 16);
        return value == null ? match.group(0)! : String.fromCharCode(value);
      }
      if (code.startsWith('#')) {
        final value = int.tryParse(code.substring(1));
        return value == null ? match.group(0)! : String.fromCharCode(value);
      }
      return switch (code.toLowerCase()) {
        'amp' => '&',
        'lt' => '<',
        'gt' => '>',
        'quot' => '"',
        'apos' => "'",
        'nbsp' => ' ',
        _ => match.group(0)!,
      };
    },
  );
}
