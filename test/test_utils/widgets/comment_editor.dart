import 'package:flutter/widgets.dart';

class CommentEditor extends StatefulWidget {
  const CommentEditor({
    super.key,
    required this.maxLength,
    this.trimOnSubmit = true,
  });

  final int maxLength;
  final bool trimOnSubmit;

  @override
  CommentEditorState createState() => CommentEditorState();
}

class CommentEditorState extends State<CommentEditor> {
  final controller = TextEditingController();
  final focusNode = FocusNode();

  String storedComment = '';

  @override
  void dispose() {
    controller.dispose();
    focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      key: UniqueKey(),
      textDirection: TextDirection.ltr,
      child: Column(
        children: [
          EditableText(
            controller: controller,
            focusNode: focusNode,
            style: const TextStyle(fontSize: 14, color: Color(0xFF000000)),
            cursorColor: const Color(0xFF000000),
            backgroundCursorColor: const Color(0xFF888888),
          ),
          GestureDetector(
            onTap: () {
              var text = controller.text;
              if (widget.trimOnSubmit) {
                text = text.trim();
              }
              if (text.length > widget.maxLength) {
                // Truncate without splitting a UTF-16 surrogate pair.
                var end = widget.maxLength;
                final unit = text.codeUnitAt(end - 1);
                if (unit >= 0xD800 && unit <= 0xDBFF) {
                  end--;
                }
                text = text.substring(0, end);
                if (widget.trimOnSubmit) {
                  text = text.trimRight();
                }
              }
              storedComment = text;
            },
            child: const Text('Submit'),
          ),
        ],
      ),
    );
  }
}
