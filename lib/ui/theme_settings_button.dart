import 'package:material_ui/material_ui.dart';

import '../core/settings.dart';
import 'style.dart';

class ThemeSettingsButton extends StatelessWidget {
  const ThemeSettingsButton({super.key, required this.settings});
  final AppSettings settings;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: '设置',
    style: IconButton.styleFrom(fixedSize: const Size.square(actionHeight)),
    onPressed: () => _showSettings(context),
    icon: const Icon(Icons.settings_outlined, size: 21),
  );

  Future<void> _showSettings(BuildContext context) async {
    final mode = await showDialog<ThemeMode>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('设置'),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 8, 24, 8),
            child: Text('主题'),
          ),
          for (final option in const {
            ThemeMode.light: '浅色',
            ThemeMode.dark: '深色',
            ThemeMode.system: '跟随系统',
          }.entries)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: ListTile(
                shape: controlShape,
                selectedTileColor: context.colors.primaryContainer,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                selected: settings.themeMode == option.key,
                leading: Icon(switch (option.key) {
                  ThemeMode.light => Icons.light_mode_outlined,
                  ThemeMode.dark => Icons.dark_mode_outlined,
                  ThemeMode.system => Icons.brightness_auto_outlined,
                }),
                title: Text(option.value),
                trailing: settings.themeMode == option.key
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(context, option.key),
              ),
            ),
        ],
      ),
    );
    if (mode == null || !context.mounted) return;
    settings.updateThemeMode(mode);
    await settings.flush();
  }
}
