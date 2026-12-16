import 'package:material_ui/material_ui.dart';

class ProgrammingKeyboard extends StatelessWidget {
  const ProgrammingKeyboard({
    super.key,
    required this.onInsert,
  });

  final ValueChanged<String> onInsert;

  static const List<String> _keys = [
    'Tab',
    '()',
    '{}',
    '[]',
    '=>',
    '=',
    ';',
    ':',
    '.',
    "'",
    '"',
  ];

  String _valueFor(String key) {
    switch (key) {
      case 'Tab':
        return '    ';
      case '()':
        return '()';
      case '{}':
        return '{}';
      case '[]':
        return '[]';
      default:
        return key;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      color: const Color(0xFF111A27),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _keys.length,
        separatorBuilder: (context, index) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final key = _keys[index];

          return Material(
            color: const Color(0xFF29384B),
            borderRadius: BorderRadius.circular(7),
            child: InkWell(
              borderRadius: BorderRadius.circular(7),
              onTap: () => onInsert(_valueFor(key)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 38),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Center(
                    child: Text(
                      key,
                      style: const TextStyle(
                        color: Color(0xFFD4DCE7),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
