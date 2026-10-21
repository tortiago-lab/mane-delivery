import 'package:flutter/material.dart';

import '../home/home_screen.dart';
import '../orders/orders_screen.dart';
import '../profile/profile_screen.dart';
import '../search/search_screen.dart';

// Identidade visual premium do Mané Delivery.
const Color _backgroundColor = Color(0xFFFFFFFF);
const Color _surfaceColor = Colors.white;
const Color _accentColor = Color(0xFFFFC400);
const Color _mutedColor = Color(0xFF74777C);
const Color _borderColor = Color(0xFFE8E8E8);

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;

  final List<Widget> _pages = const [
    HomeScreen(),
    SearchScreen(),
    OrdersScreen(),
    ProfileScreen(),
  ];

  void _selectTab(int index) {
    if (_currentIndex == index) return;

    setState(() {
      _currentIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _backgroundColor,
      body: IndexedStack(index: _currentIndex, children: _pages),
      bottomNavigationBar: ColoredBox(
        color: _backgroundColor,
        child: _PremiumBottomNavigation(
          selectedIndex: _currentIndex,
          onSelected: _selectTab,
        ),
      ),
    );
  }
}

class _PremiumBottomNavigation extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const _PremiumBottomNavigation({
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    const items = [
      _NavigationItemData(
        label: 'Início',
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
      ),
      _NavigationItemData(
        label: 'Buscar',
        icon: Icons.search_rounded,
        selectedIcon: Icons.manage_search_rounded,
      ),
      _NavigationItemData(
        label: 'Pedidos',
        icon: Icons.receipt_long_outlined,
        selectedIcon: Icons.receipt_long_rounded,
      ),
      _NavigationItemData(
        label: 'Perfil',
        icon: Icons.person_outline_rounded,
        selectedIcon: Icons.person_rounded,
      ),
    ];

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 7, 12, 10),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: _surfaceColor,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: _borderColor),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          children: List.generate(items.length, (index) {
            final item = items[index];
            final selected = selectedIndex == index;

            return Expanded(
              child: Semantics(
                button: true,
                selected: selected,
                label: item.label,
                child: InkWell(
                  onTap: () => onSelected(index),
                  borderRadius: BorderRadius.circular(20),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? _accentColor : Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: selected
                            ? _accentColor
                            : Colors.transparent,
                      ),
                      boxShadow: selected
                          ? const [
                              BoxShadow(
                                color: Color(0x33FFC400),
                                blurRadius: 16,
                                offset: Offset(0, 5),
                              ),
                            ]
                          : null,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: Icon(
                            selected ? item.selectedIcon : item.icon,
                            key: ValueKey('$index-$selected'),
                            color: selected
                                ? const Color(0xFF1C1C1C)
                                : _mutedColor,
                            size: selected ? 25 : 23,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selected
                                ? const Color(0xFF1C1C1C)
                                : _mutedColor,
                            fontSize: 10.5,
                            fontWeight: selected
                                ? FontWeight.w900
                                : FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _NavigationItemData {
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const _NavigationItemData({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });
}
