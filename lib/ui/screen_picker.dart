import 'package:material_ui/material_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'style.dart';

class ScreenPicker extends StatefulWidget {
  const ScreenPicker({super.key});
  @override
  State<ScreenPicker> createState() => _ScreenPickerState();
}

class _ScreenPickerState extends State<ScreenPicker> {
  List<DesktopCapturerSource>? _sources;
  DesktopCapturerSource? _selected;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _sources = null;
    });
    try {
      final sources = await desktopCapturer.getSources(
        types: [SourceType.Screen],
        thumbnailSize: ThumbnailSize(480, 270),
      );
      if (!mounted) return;
      setState(() {
        _sources = sources;
        _selected = sources.firstOrNull;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '无法读取显示器：$e');
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: context.colors.surface,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 760,
        maxHeight: MediaQuery.sizeOf(context).height * .85,
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '选择要共享的屏幕',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: '取消共享',
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '整个显示器的内容都会对房间内的成员可见。',
              style: TextStyle(
                color: context.colors.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 24),
            Flexible(
              child: _error != null
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!),
                          TextButton(
                            style: dialogActionStyle,
                            onPressed: _load,
                            child: const Text('重试'),
                          ),
                        ],
                      ),
                    )
                  : _sources == null
                  ? const SizedBox(
                      height: 160,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _sources!.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text('没有找到可共享的显示器，请在已登录的图形桌面中重试。'),
                    )
                  : SingleChildScrollView(
                      child: LayoutBuilder(
                        builder: (context, constraints) => Wrap(
                          spacing: 16,
                          runSpacing: 16,
                          children: [
                            for (var i = 0; i < _sources!.length; i++)
                              SizedBox(
                                width: constraints.maxWidth < 500
                                    ? constraints.maxWidth
                                    : (constraints.maxWidth - 16) / 2,
                                child: _source(_sources![i], i),
                              ),
                          ],
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  Icons.volume_off_outlined,
                  size: 17,
                  color: context.colors.onSurfaceVariant,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '只共享画面，不采集系统音频和麦克风。',
                    style: TextStyle(
                      color: context.colors.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  style: dialogActionStyle,
                  onPressed: () => Navigator.pop(context),
                  child: const Text('取消'),
                ),
                const SizedBox(width: actionGap),
                FilledButton.icon(
                  style: dialogActionStyle,
                  onPressed:
                      _selected == null || _sources == null || _error != null
                      ? null
                      : () => Navigator.pop(context, _selected),
                  icon: const Icon(Icons.screen_share_outlined, size: 18),
                  label: const Text('开始共享'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget _source(DesktopCapturerSource source, int index) {
    final selected = _selected?.id == source.id;
    return InkWell(
      onTap: () => setState(() => _selected = source),
      borderRadius: controlRadius,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 140),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: selected
              ? context.colors.primaryContainer
              : Colors.transparent,
          border: Border.all(
            color: selected
                ? context.colors.primary
                : context.colors.outlineVariant,
            width: 2,
          ),
          borderRadius: controlRadius,
        ),
        child: Column(
          children: [
            ClipRRect(
              borderRadius: iconRadius,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: source.thumbnail == null
                    ? ColoredBox(
                        color: context.colors.surfaceContainerHighest,
                        child: Icon(
                          Icons.desktop_windows_outlined,
                          color: context.colors.onSurfaceVariant,
                          size: 40,
                        ),
                      )
                    : Image.memory(
                        source.thumbnail!,
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 12, 6, 5),
              child: Row(
                children: [
                  Icon(
                    Icons.desktop_windows_outlined,
                    size: 17,
                    color: context.colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      '显示器 ${index + 1} · ${source.name}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined,
                    color: selected
                        ? context.colors.primary
                        : context.colors.onSurfaceVariant,
                    size: 19,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
