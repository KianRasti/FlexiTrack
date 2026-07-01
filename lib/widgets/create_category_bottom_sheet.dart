import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../utils/theme.dart';

class CreateCategoryBottomSheet extends StatefulWidget {
  const CreateCategoryBottomSheet({super.key});

  @override
  State<CreateCategoryBottomSheet> createState() => _CreateCategoryBottomSheetState();
}

class _CreateCategoryBottomSheetState extends State<CreateCategoryBottomSheet> {
  final _nameController = TextEditingController();
  String _selectedColor = '#E91E63';
  String _selectedIcon = 'productivity';

  final List<String> _colors = [
    '#E91E63', // Pink
    '#FF9800', // Orange
    '#FFC107', // Amber
    '#4CAF50', // Green
    '#009688', // Teal
    '#2196F3', // Blue
    '#3F51B5', // Indigo
    '#9C27B0', // Purple
    '#9E9E9E', // Grey
  ];

  final List<String> _icons = [
    'finance',
    'productivity',
    'hobbies',
    'home',
    'book',
    'run',
    'food',
    'work',
    'school',
    'travel',
    'social',
    'meditation',
    'sleep',
    'water',
    'pet',
    'music',
    'shopping',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Color _parseColor(String hexStr) {
    try {
      final buffer = StringBuffer();
      if (hexStr.length == 6 || hexStr.length == 7) buffer.write('ff');
      buffer.write(hexStr.replaceFirst('#', ''));
      return Color(int.parse(buffer.toString(), radix: 16));
    } catch (_) {
      return Colors.grey;
    }
  }

  IconData _getCategoryIcon(String iconName) {
    switch (iconName) {
      case 'health':
        return Icons.favorite;
      case 'finance':
        return Icons.attach_money;
      case 'productivity':
        return Icons.task_alt;
      case 'fitness':
        return Icons.fitness_center;
      case 'hobbies':
        return Icons.palette;
      case 'home':
        return Icons.home;
      case 'book':
        return Icons.book;
      case 'run':
        return Icons.directions_run;
      case 'food':
        return Icons.fastfood;
      case 'spa':
        return Icons.spa;
      case 'work':
        return Icons.work;
      case 'school':
        return Icons.school;
      case 'travel':
        return Icons.flight;
      case 'social':
        return Icons.people;
      case 'meditation':
        return Icons.self_improvement;
      case 'sleep':
        return Icons.bedtime;
      case 'water':
        return Icons.water_drop;
      case 'pet':
        return Icons.pets;
      case 'music':
        return Icons.music_note;
      case 'shopping':
        return Icons.shopping_cart;
      default:
        return Icons.category;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Container(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      decoration: BoxDecoration(
        color: isDark ? colors.background : Colors.white,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Create Custom Category',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: 'Category Name',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'SELECT COLOR',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 48,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _colors.length,
                itemBuilder: (context, index) {
                  final hex = _colors[index];
                  final color = _parseColor(hex);
                  final isSelected = _selectedColor == hex;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedColor = hex),
                    child: Container(
                      margin: const EdgeInsets.only(right: 12),
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: isSelected
                            ? Border.all(
                                color: isDark ? Colors.white : Colors.black,
                                width: 3,
                              )
                            : null,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'SELECT ICON',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: _icons.map((iconName) {
                final icon = _getCategoryIcon(iconName);
                final isSelected = _selectedIcon == iconName;
                final color = _parseColor(_selectedColor);
                return GestureDetector(
                  onTap: () => setState(() => _selectedIcon = iconName),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? color.withValues(alpha: 0.2)
                          : (isDark ? Colors.grey[800] : Colors.grey[100]),
                      borderRadius: BorderRadius.circular(12),
                      border: isSelected
                          ? Border.all(color: color, width: 2)
                          : Border.all(color: Colors.transparent, width: 2),
                    ),
                    child: Icon(
                      icon,
                      color: isSelected ? color : (isDark ? Colors.white : Colors.black87),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: () async {
                  final name = _nameController.text.trim();
                  if (name.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Please enter a category name.')),
                    );
                    return;
                  }
                  final appState = Provider.of<AppState>(context, listen: false);
                  final category = await appState.addCategory(name, _selectedIcon, _selectedColor);
                  if (context.mounted) {
                    Navigator.pop(context, category);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Create Category'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
