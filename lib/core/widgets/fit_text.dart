import 'package:flutter/material.dart';

/// One line of text that shrinks to fit instead of being cut off. For places
/// that can't grow, such as drop-down choices, where Malayalam and Tamil words
/// are longer than the English ones.
class FitText extends StatelessWidget {
  const FitText(this.text, {super.key, this.style, this.alignment = AlignmentDirectional.centerStart});

  final String text;
  final TextStyle? style;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Text(text, maxLines: 1, style: style),
    );
  }
}
