import 'package:flutter/material.dart';

/// Filtro do cardápio com contagem separada e seleção acessível.
class MenuCategoryButton extends StatelessWidget {
  const MenuCategoryButton({
    required this.label,
    required this.count,
    required this.icon,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final int count;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  static const _ink = Color(0xFF202322);
  static const _yellow = Color(0xFFFFC400);

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(18));
    return Semantics(
      button: true,
      selected: selected,
      label: '$label, $count ${count == 1 ? 'produto' : 'produtos'}',
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          constraints: const BoxConstraints(maxWidth: 300, minHeight: 56),
          decoration: BoxDecoration(
            color: selected ? _ink : Colors.white,
            borderRadius: radius,
            border: Border.all(
              color: selected ? _ink : const Color(0xFFE5E8E6),
            ),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x1F202322),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ]
                : const [],
          ),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: selected
                              ? const Color(0x26FFC400)
                              : const Color(0xFFF2F4F2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          icon,
                          size: 19,
                          color: selected ? _yellow : const Color(0xFF68736C),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selected ? Colors.white : _ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        constraints: const BoxConstraints(
                          minWidth: 26,
                          minHeight: 26,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: selected ? _yellow : const Color(0xFFF0F2F0),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            color: selected ? _ink : const Color(0xFF68736C),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
