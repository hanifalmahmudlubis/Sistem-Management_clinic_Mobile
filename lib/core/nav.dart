import 'package:flutter/material.dart';

import 'theme.dart';

/// Satu tujuan di navigasi bawah.
class NavItem {
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  const NavItem(this.label, this.icon, this.selectedIcon);
}

/// Navigasi bawah berbentuk pil mengambang hijau gelap: ikon garis putih, item aktif = lingkaran putih berisi ikon hijau.
/// Tanpa label tampak; setiap item punya label semantik + tooltip dan target sentuh 52dp.
class FloatingNavBar extends StatelessWidget {
  final List<NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  const FloatingNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, Gap.lg),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Container(
              height: 68,
              decoration: BoxDecoration(
                color: AppColors.deep,
                borderRadius: BorderRadius.circular(999),
                border: dark ? Border.all(color: AppColors.lineDark) : null,
                boxShadow: const [BoxShadow(color: Color(0x1A163F29), blurRadius: 10, offset: Offset(0, 3))],
              ),
              padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (var i = 0; i < items.length; i++)
                    _NavButton(
                      item: items[i],
                      selected: i == selectedIndex,
                      onTap: () => onSelected(i),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  final NavItem item;
  final bool selected;
  final VoidCallback onTap;
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: item.label,
      child: Semantics(
        button: true,
        selected: selected,
        label: item.label,
        child: ExcludeSemantics(
          child: InkResponse(
            onTap: onTap,
            radius: 30,
            child: SizedBox(
              width: 52,
              height: 52,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: selected ? Colors.white : Colors.transparent,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  selected ? item.selectedIcon : item.icon,
                  size: 24,
                  color: selected ? AppColors.forest : Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
