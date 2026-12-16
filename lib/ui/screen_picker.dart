import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_info.dart';
import '../core/source_preview_stub.dart'
    if (dart.library.io) '../core/source_preview.dart';
import 'style.dart';

class ScreenPicker extends StatefulWidget {
  const ScreenPicker({super.key});
  @override
  State<ScreenPicker> createState() => _ScreenPickerState();
}

class _ScreenPickerState extends State<ScreenPicker>
    with SingleTickerProviderStateMixin {
  static const _types = [SourceType.Screen, SourceType.Window];
  static const _channel = MethodChannel('FlutterWebRTC.Method');
  late final TabController _tabs;
  final _scroll = {for (final type in _types) type: ScrollController()};
  final _choices = <SourceType, String>{};
  final _images = <String, Uint8List?>{};
  List<DesktopCapturerSource>? _sources;
  bool _failed = false;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 2,
      vsync: this,
      animationDuration: const Duration(milliseconds: 220),
    )..addListener(_tabChanged);
    _load();
  }

  void _tabChanged() => setState(() {});

  void _clearImages() {
    for (final bytes in _images.values.nonNulls) {
      MemoryImage(bytes).evict();
    }
    _images.clear();
  }

  @override
  void dispose() {
    _tabs.dispose();
    for (final controller in _scroll.values) {
      controller.dispose();
    }
    _clearImages();
    super.dispose();
  }

  Future<void> _load() async {
    final revision = ++_revision;
    setState(() {
      _failed = false;
      _sources = null;
      _clearImages();
    });
    final size = ThumbnailSize(480, 270);
    try {
      final all = await desktopCapturer.getSources(
        types: _types,
        thumbnailSize: size,
      );
      final ownId = await ownSourceWindow();
      final sources = all
          .where(
            (s) =>
                s.type != SourceType.Window ||
                ((ownId == null || int.tryParse(s.id) != ownId) &&
                    s.name.trim().toLowerCase() !=
                        applicationName.toLowerCase() &&
                    isShareableWindow(s.id)),
          )
          .toList();
      if (!mounted || revision != _revision) return;
      setState(() {
        _sources = sources;
        _choices.removeWhere(
          (type, id) => !sources.any((s) => s.type == type && s.id == id),
        );
        final screens = sources.where((s) => s.type == SourceType.Screen);
        if (revision == 1 && screens.length == 1) {
          _choices[SourceType.Screen] = screens.single.id;
        }
      });
      // Desktop enumeration currently returns metadata only. Request snapshots
      // serially so dismissing the dialog stops the queue after the current item.
      final queue = sources.toList();
      while (mounted && revision == _revision && queue.isNotEmpty) {
        final index = queue.indexWhere((s) => s.type == _types[_tabs.index]);
        final source = queue.removeAt(index < 0 ? 0 : index);
        Uint8List? bytes = source.thumbnail;
        try {
          if (bytes == null || bytes.isEmpty) {
            bytes = await _channel.invokeMethod<Uint8List>(
              'getDesktopSourceThumbnail',
              {'sourceId': source.id, 'thumbnailSize': size.toMap()},
            );
          }
        } catch (_) {
          // A minimized or protected window may have no preview.
        }
        if (!mounted || revision != _revision) return;
        if (bytes == null || bytes.isEmpty) {
          try {
            bytes = await nativePreview(
              source.id,
              source.type == SourceType.Window,
            );
          } catch (_) {
            // The native window may disappear between enumeration and capture.
          }
        }
        if (!mounted || revision != _revision) return;
        setState(() => _images[source.id] = bytes);
      }
    } catch (_) {
      if (mounted && revision == _revision) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = _types[_tabs.index];
    final selected = _sources
        ?.where((s) => s.type == type && s.id == _choices[type])
        .firstOrNull;
    final compact = MediaQuery.sizeOf(context).width < 620;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: context.colors.surface,
      child: SizedBox(
        width: 800,
        height: 620,
        child: Padding(
          padding: EdgeInsets.all(compact ? 12 : 20),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '选择共享源',
                      style: Theme.of(context).dialogTheme.titleTextStyle,
                    ),
                  ),
                  IconButton(
                    tooltip: '刷新预览',
                    onPressed: _sources == null ? null : _load,
                    icon: const Icon(Icons.refresh),
                  ),
                  IconButton(
                    tooltip: '取消共享',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              TabBar(
                labelColor: context.colors.primary,
                unselectedLabelColor: context.colors.onSurfaceVariant,
                indicatorColor: context.colors.primary,
                dividerColor: context.colors.outlineVariant,
                labelStyle: const TextStyle(
                  fontFamily: appFontFamily,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
                controller: _tabs,
                tabs: const [
                  Tab(text: '整个屏幕'),
                  Tab(text: '应用窗口'),
                ],
              ),
              Expanded(
                child: _failed
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('无法读取共享源，请检查屏幕录制权限。'),
                            TextButton(
                              onPressed: _load,
                              child: const Text('重试'),
                            ),
                          ],
                        ),
                      )
                    : _sources == null
                    ? const Center(child: CircularProgressIndicator())
                    : MediaQuery.disableAnimationsOf(context)
                    ? _grid(type)
                    : TabBarView(
                        controller: _tabs,
                        physics: const NeverScrollableScrollPhysics(),
                        children: [for (final kind in _types) _grid(kind)],
                      ),
              ),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: compact
                        ? const SizedBox.shrink()
                        : Text(
                            type == SourceType.Screen
                                ? '共享整个显示器画面，不含音频'
                                : '仅共享所选窗口画面，不含音频',
                            style: TextStyle(
                              fontSize: 13,
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                  ),
                  TextButton(
                    style: compact ? null : dialogActionStyle,
                    onPressed: () => Navigator.pop(context),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: actionGap),
                  FilledButton.icon(
                    style: compact ? null : actionStyle(width: 144),
                    onPressed: selected == null || _tabs.indexIsChanging
                        ? null
                        : () => Navigator.pop(context, selected),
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
  }

  Widget _grid(SourceType type) {
    final items = _sources!.where((s) => s.type == type).toList();
    if (items.isEmpty) {
      return Center(
        child: Text(
          type == SourceType.Screen ? '没有找到显示器' : '没有可共享的窗口，请打开应用后刷新。',
        ),
      );
    }
    final scroll = _scroll[type]!;
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth < 440
            ? 1
            : box.maxWidth >= 690 && type == SourceType.Window
            ? 3
            : 2;
        final width = (box.maxWidth - 16 - (columns - 1) * 14) / columns;
        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: RawScrollbar(
            thickness: 6,
            radius: const Radius.circular(3),
            mainAxisMargin: 8,
            thumbColor: context.colors.onSurfaceVariant.withValues(alpha: .5),
            controller: scroll,
            thumbVisibility: true,
            interactive: true,
            child: GridView.builder(
              key: PageStorageKey(type),
              controller: scroll,
              primary: false,
              padding: const EdgeInsets.fromLTRB(0, 16, 16, 16),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                mainAxisExtent:
                    (width - 16) * 9 / 16 +
                    42 +
                    MediaQuery.textScalerOf(context).scale(14),
              ),
              itemCount: items.length,
              itemBuilder: (_, i) => _tile(items[i], i),
            ),
          ),
        );
      },
    );
  }

  Widget _tile(DesktopCapturerSource source, int index) {
    final selected = _choices[source.type] == source.id;
    final name = source.name.trim();
    final title = source.type == SourceType.Screen
        ? '显示器 ${index + 1}${name.isEmpty ? '' : ' · $name'}'
        : name.isEmpty
        ? '未命名窗口 ${index + 1}'
        : name;
    final bytes = _images[source.id];
    const unavailable = Center(
      child: Text('暂无预览', style: TextStyle(fontSize: 12)),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Tooltip(
        message: title,
        child: InkWell(
          borderRadius: controlRadius,
          onTap: () => setState(() => _choices[source.type] = source.id),
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 140),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: selected
                  ? context.colors.primaryContainer
                  : Colors.transparent,
              borderRadius: controlRadius,
              border: Border.all(
                width: 2,
                color: selected
                    ? context.colors.primary
                    : context.colors.outlineVariant,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: iconRadius,
                    child: ColoredBox(
                      color: context.colors.surfaceContainerHighest,
                      child: !_images.containsKey(source.id)
                          ? const Center(
                              child: SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : bytes == null || bytes.isEmpty
                          ? unavailable
                          : Image.memory(
                              bytes,
                              fit: BoxFit.contain,
                              excludeFromSemantics: true,
                              errorBuilder: (_, _, _) => unavailable,
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 9),
                Row(
                  children: [
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.circle_outlined,
                      size: 19,
                      color: selected
                          ? context.colors.primary
                          : context.colors.onSurfaceVariant,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
