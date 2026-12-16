import 'desktop_frame.dart' if (dart.library.js_interop) 'web_frame.dart';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../core/protocol.dart';
import '../core/settings.dart';
import '../session/media_hub.dart';
import '../session/session_controller.dart';
import 'screen_picker.dart';
import 'style.dart';
import 'browser_icon.dart';
import 'desktop_system_icon.dart';
import 'theme_settings_button.dart';

class Room extends StatefulWidget {
  const Room({
    super.key,
    required this.session,
    required this.settings,
    this.joinDialog,
  });
  final Widget? joinDialog;
  final AppSettings settings;
  final SessionController session;
  @override
  State<Room> createState() => _RoomState();
}

class _RoomState extends State<Room> {
  final _notice = AppNotice();
  static const _barPadding = 12.0;

  static const _addressHeight = 40.0;
  double _barHeight(double width) =>
      actionHeight + 2 * _barPadding + (width < 740 ? _addressHeight : 0);

  @override
  void dispose() {
    _notice.dismiss();
    super.dispose();
  }

  String? _focused;
  bool _gallerySelected = false, _controlsVisible = true, _membersOpen = true;

  void _openStream(String id) => setState(() {
    _focused = id;
    _gallerySelected = false;
    _controlsVisible = true;
  });

  void _openGallery() => setState(() {
    _focused = null;
    _gallerySelected = true;
    _controlsVisible = true;
  });

  void _showMembers() => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * .65,
      child: ListenableBuilder(listenable: s, builder: (_, _) => _members()),
    ),
  );
  bool _picking = false;
  bool _qualityOpen = false;
  ShareQuality _quality = ShareQuality.balanced;
  SessionController get s => widget.session;

  bool get _pending => widget.joinDialog != null;
  bool get _canStart =>
      !_pending && s.captureRestriction == null && !s.mediaBusy && !_picking;

  Widget _viewOnlyNotice() {
    final dark = context.colors.brightness == Brightness.dark;
    final foreground = dark ? const Color(0xFFFFD28A) : const Color(0xFF793A00);
    return Tooltip(
      message: '如需共享，请使用支持屏幕采集的安全连接或 HiveCast 客户端',
      child: Material(
        key: const ValueKey('view-only'),
        color: dark ? const Color(0xFF503410) : const Color(0xFFFFE6B3),
        shape: StadiumBorder(
          side: BorderSide(color: dark ? brandAmber : const Color(0xFFE89A25)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40, maxWidth: 310),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.warning_amber_rounded, size: 21, color: foreground),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${s.captureRestriction} · 仅可观看',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: foreground,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _share() async {
    if (!_canStart) return;
    if (kIsWeb || Platform.isAndroid) {
      await s.startSharing(null, _quality);
      return;
    }
    setState(() => _picking = true);
    final source = await showDialog<DesktopCapturerSource>(
      context: context,
      builder: (_) => const ScreenPicker(),
    );
    if (!mounted) return;
    setState(() => _picking = false);
    if (source != null && s.connected) await s.startSharing(source, _quality);
  }

  Future<void> _leave() async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.isHost ? '结束这个房间？' : '离开房间？'),
        content: Text(
          s.isHost
              ? '你是房间主机。结束后，所有成员都会断开连接，屏幕共享也会停止。'
              : '你的屏幕共享将停止，可以随时使用主机地址重新加入。',
        ),
        actions: [
          TextButton(
            style: dialogActionStyle.merge(
              TextButton.styleFrom(
                foregroundColor: context.colors.error,
                overlayColor: context.colors.error,
              ),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.isHost ? '结束房间' : '离开'),
          ),
          FilledButton(
            style: dialogActionStyle,
            onPressed: () => Navigator.pop(context, false),
            child: const Text('继续协作'),
          ),
        ],
      ),
    );
    if (approved == true) await s.leave();
  }

  Future<void> _copyAddress() async {
    await Clipboard.setData(ClipboardData(text: s.address));
    if (!mounted) return;
    _notice.show(context, '房间地址已复制');
  }

  ButtonStyle _actionStyle({bool destructive = false, double width = 128}) =>
      actionStyle(
        width: width,
        background: destructive ? context.colors.errorContainer : null,
        foreground: destructive ? context.colors.onErrorContainer : null,
      );
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final landscape =
          constraints.maxWidth > constraints.maxHeight &&
          constraints.maxHeight <= 480;
      final streams = _pending
          ? const <Member>[]
          : s.members.where((m) => m.sharing).toList();
      final selected = streams.where((m) => m.id == _focused).firstOrNull;
      final focus =
          selected ??
          (landscape && !_gallerySelected
              ? streams.where((m) => m.id != s.selfId).firstOrNull ??
                    streams.firstOrNull
              : null);
      return PopScope(
        canPop: kIsWeb || !Platform.isAndroid,
        onPopInvokedWithResult: (popped, _) {
          if (popped) return;
          if (focus != null) {
            _openGallery();
          } else {
            _leave();
          }
        },
        child: CallbackShortcuts(
          bindings: {
            if (focus != null) ...{
              const SingleActivator(LogicalKeyboardKey.escape): _openGallery,
              const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                  _step(focus, streams, -1),
              const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                  _step(focus, streams, 1),
            },
          },
          child: Focus(
            autofocus: !_pending,
            child: Builder(
              builder: (context) {
                final width = constraints.maxWidth;
                final wide =
                    !landscape &&
                    width >= (!kIsWeb && Platform.isAndroid ? 1000 : 740);
                if (focus != null) {
                  if (width >= 740 &&
                      !landscape &&
                      _controlsVisible &&
                      streams.length > 1) {
                    return Row(
                      children: [
                        Expanded(child: _stage(focus, streams)),
                        const VerticalDivider(width: 1),
                        SizedBox(
                          width: width >= 1100 ? 208 : 156,
                          child: _otherStreams(focus, streams),
                        ),
                      ],
                    );
                  }
                  return _stage(focus, streams);
                }
                final gallery = Column(
                  children: [
                    _header(width, wide: wide, streams: streams),
                    const Divider(height: 1),
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                            child: ColoredBox(
                              color: context.colors.surfaceContainerLow,
                              child:
                                  widget.joinDialog ??
                                  Padding(
                                    padding: EdgeInsets.all(
                                      landscape
                                          ? 6
                                          : wide
                                          ? 16
                                          : 10,
                                    ),
                                    child: streams.isEmpty
                                        ? _empty()
                                        : _gallery(streams),
                                  ),
                            ),
                          ),
                          if (wide) _memberSidebar(),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    _toolbar(width, wide: wide),
                  ],
                );
                if (!_pending) return gallery;
                // Keep the form mounted when the on-screen keyboard reduces height.
                final minimum = _barHeight(width) * 2 + 340;
                return SingleChildScrollView(
                  child: SizedBox(
                    height: constraints.maxHeight.clamp(
                      minimum,
                      double.infinity,
                    ),
                    child: gallery,
                  ),
                );
              },
            ),
          ),
        ),
      );
    },
  );
  Widget _header(
    double width, {
    required bool wide,
    required List<Member> streams,
  }) => SizedBox(
    key: const ValueKey('room-header'),
    height:
        _barHeight(width) +
        (s.captureRestriction != null && width < 740 ? 12 : 0),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (s.captureRestriction != null && width < 740) ...[
            _viewOnlyNotice(),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              if (width >= 600) ...[
                if (s.captureRestriction != null && width >= 740 && width < 900)
                  const AppLogo()
                else
                  const Brand(),
                const SizedBox(width: 20),
              ],
              Expanded(
                child: WindowDragArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (width < 600)
                        const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Brand(compact: true),
                        ),
                      Text(
                        s.roomName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (wide && streams.isNotEmpty)
                TextButton.icon(
                  icon: const Icon(Icons.fit_screen_outlined),
                  label: const Text('聚焦视图'),
                  onPressed: () => _openStream(
                    (streams.where((m) => m.id != s.selfId).firstOrNull ??
                            streams.first)
                        .id,
                  ),
                ),
              if (s.captureRestriction != null && width >= 740)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: _viewOnlyNotice(),
                ),
              ThemeSettingsButton(settings: widget.settings),
              if (!wide && !kIsWeb && !_pending) _leaveButton(),
              const WindowControls(),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _leaveButton({double width = 128}) => FilledButton.icon(
    onPressed: _pending ? null : _leave,
    key: const ValueKey('leave-room'),
    style: _actionStyle(destructive: !_pending, width: width),
    label: Text(s.isHost ? '结束房间' : '离开房间'),
    icon: const Icon(Icons.logout_rounded, size: 19),
  );
  Widget _memberSidebar() => TweenAnimationBuilder<double>(
    key: const ValueKey('member-sidebar'),
    tween: Tween<double>(end: _membersOpen ? 1 : 0),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220),
    curve: Curves.easeInOutCubic,
    builder: (context, progress, child) {
      if (progress == 0) return const SizedBox.shrink();
      // Reveal the full-width panel without reflowing member names.
      return ClipRect(
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: progress,
          child: child,
        ),
      );
    },
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const VerticalDivider(width: 1),
        SizedBox(
          width: 224,
          child: Material(color: context.colors.surface, child: _members()),
        ),
      ],
    ),
  );

  // Pin the local member and host without reordering the shared gallery.
  Widget _members() => _memberList([
    ...s.members.where((m) => m.id == s.selfId),
    if (s.hostId != s.selfId) ...s.members.where((m) => m.id == s.hostId),
    ...s.members.where((m) => m.id != s.selfId && m.id != s.hostId),
  ]);

  Widget _memberList(List<Member> members) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Row(
          children: [
            const SectionLabel('房间成员'),
            const Spacer(),
            Text(
              _pending && members.isEmpty ? '—' : '${members.length}',
              style: TextStyle(
                color: context.colors.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
      Expanded(
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          itemCount: _pending && members.isEmpty ? 1 : members.length,
          separatorBuilder: (_, _) => const SizedBox(height: 4),
          itemBuilder: (context, i) {
            if (members.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(12),
                child: Text(s.error ?? '正在获取成员…'),
              );
            }
            final member = members[i];
            final me = member.id == s.selfId;
            final outgoing = s.media?.errors[(s.selfId, member.id)];
            final incoming = s.media?.errors[(member.id, s.selfId)];
            final status = _videoStatus(member);
            final platform = me
                ? (kIsWeb ? 'web' : Platform.operatingSystem)
                : member.platform;
            final browser = me ? s.browser : member.browser;
            final distribution = me ? s.distribution : member.distribution;
            final (device, deviceIcon) = switch (platform) {
              'web' => (browser.label, BrowserIcon(browser, size: 17)),
              'android' => ('Android', const Icon(Icons.smartphone_rounded)),
              'windows' => ('Windows', const DesktopSystemIcon.windows()),
              'linux' => (
                distribution.label,
                DesktopSystemIcon.linux(distribution),
              ),
              _ => ('设备类型未知', const Icon(Icons.devices_other_rounded)),
            };
            final messages = [
              if (outgoing != null) '发送：$outgoing',
              if (incoming != null) '接收：$incoming',
            ];
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: me
                    ? context.colors.primary.withValues(alpha: .06)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Tooltip(
                    message: device,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: context.colors.surfaceContainerHighest,
                        borderRadius: controlRadius,
                      ),
                      child: IconTheme.merge(
                        data: IconThemeData(
                          size: 17,
                          color: context.colors.onSurfaceVariant,
                        ),
                        child: deviceIcon,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DefaultTextStyle.merge(
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          child: Row(
                            children: [
                              Flexible(
                                child: Tooltip(
                                  message: member.name,
                                  child: Text(
                                    member.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              if (me) const Text('（你）', maxLines: 1),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${member.id == s.hostId ? '主机 · ' : ''}${status.label}',
                          style: TextStyle(fontSize: 10, color: status.color),
                        ),
                        if (messages.isNotEmpty)
                          Text(
                            messages.join('\n'),
                            style: TextStyle(
                              fontSize: 10,
                              color: context.colors.error,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(status.icon, size: 16, color: status.color),
                ],
              ),
            );
          },
        ),
      ),
    ],
  );

  Widget _empty() => Center(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppLogo(size: 56),
          const SizedBox(height: 16),
          const Text(
            '暂无共享画面',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            s.captureRestriction == null ? '等待成员共享，或选择「共享我的屏幕」' : '等待成员共享',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.colors.onSurfaceVariant),
          ),
        ],
      ),
    ),
  );
  Widget _gallery(List<Member> streams) => LayoutBuilder(
    builder: (context, c) {
      final columns = streams.length == 1
          ? 1
          : c.maxWidth >= 1200 && streams.length >= 3
          ? 3
          : c.maxWidth >= 600
          ? 2
          : 1;
      if (streams.length == 1) return _tile(streams.first);
      return GridView.builder(
        itemCount: streams.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          childAspectRatio: 16 / 10,
        ),
        itemBuilder: (_, i) => _tile(streams[i]),
      );
    },
  );

  ({String label, IconData icon, Color color}) _videoStatus(Member member) {
    if (!member.sharing) {
      return (
        label: '仅观看',
        icon: Icons.visibility_outlined,
        color: context.colors.onSurfaceVariant,
      );
    }
    if (_pending) {
      return (
        label: '共享中',
        icon: Icons.screen_share_outlined,
        color: context.sharingColor,
      );
    }
    if (s.media?.errors[(member.id, s.selfId)] != null) {
      return (
        label: '共享中 · 画面异常',
        icon: Icons.videocam_off_outlined,
        color: context.colors.error,
      );
    }
    if (s.media?.hasFrame(member.id) != true) {
      return (
        label: '共享中 · 等待画面',
        icon: Icons.hourglass_empty_rounded,
        color: context.colors.primary,
      );
    }
    return (
      label: member.id == s.selfId ? '正在共享 · 本机预览' : '共享中 · 已显示画面',
      icon: Icons.screen_share_outlined,
      color: context.sharingColor,
    );
  }

  Widget _picture(Member member) {
    final renderer = s.media?.rendererFor(member.id);
    final error = s.media?.errors[(member.id, s.selfId)];
    return Stack(
      fit: StackFit.expand,
      children: [
        if (renderer != null && renderer.srcObject != null)
          RTCVideoView(
            renderer,
            objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
            mirror: false,
          ),
        if (s.media?.hasFrame(member.id) != true || error != null)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (error == null)
                    SizedBox(
                      width: 23,
                      height: 23,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: context.colors.primary,
                      ),
                    )
                  else
                    Icon(
                      Icons.wifi_off_rounded,
                      color: context.colors.onSurfaceVariant,
                    ),
                  const SizedBox(height: 12),
                  Text(
                    error ?? '正在连接画面…',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: context.colors.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  void _step(Member current, List<Member> streams, int delta) {
    if (streams.length < 2) return;
    final index = streams.indexWhere((m) => m.id == current.id);
    _openStream(streams[(index + delta) % streams.length].id);
  }

  double _swipeDistance = 0;

  Widget _otherStreams(Member active, List<Member> streams) {
    final others = streams.where((m) => m.id != active.id).toList();
    return ColoredBox(
      color: context.colors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: SectionLabel('其他共享'),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              itemCount: others.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final member = others[index];
                final status = _videoStatus(member);
                final ready =
                    s.media?.hasFrame(member.id) == true &&
                    s.media?.errors[(member.id, s.selfId)] == null;
                return Material(
                  color: context.colors.surfaceContainer,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: context.colors.outlineVariant),
                  ),
                  child: InkWell(
                    onTap: () => _openStream(member.id),
                    child: Column(
                      children: [
                        AspectRatio(
                          aspectRatio: 16 / 9,
                          child: ready || kIsWeb
                              ? _picture(member)
                              : Center(
                                  child: Tooltip(
                                    message: status.label,
                                    child: Icon(
                                      status.icon,
                                      color: status.color,
                                    ),
                                  ),
                                ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  member.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const Icon(Icons.open_in_full_rounded, size: 14),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _stage(Member member, List<Member> streams) {
    final multiple = streams.length > 1;
    final iconWidth =
        Theme.of(context).materialTapTargetSize == MaterialTapTargetSize.padded
        ? actionHeight
        : 40.0;
    Widget iconSlot(Widget child) => SizedBox(width: iconWidth, child: child);
    final noticeInBar =
        MediaQuery.sizeOf(context).width >= 740 && _controlsVisible;
    final status = _videoStatus(member);
    final controlsColor = context.colors.surface.withValues(alpha: .96);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: context.colors.surfaceContainerLowest),
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: context.colors.outlineVariant),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            button: true,
            label: _controlsVisible ? '隐藏观看控件' : '显示观看控件',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _controlsVisible = !_controlsVisible),
              onHorizontalDragStart: multiple
                  ? (_) => _swipeDistance = 0
                  : null,
              onHorizontalDragUpdate: multiple
                  ? (d) => _swipeDistance += d.delta.dx
                  : null,
              onHorizontalDragEnd: multiple
                  ? (d) {
                      final velocity = d.primaryVelocity ?? 0;
                      if (_swipeDistance.abs() >= 48 || velocity.abs() >= 400) {
                        _step(
                          member,
                          streams,
                          (_swipeDistance == 0 ? velocity : _swipeDistance) < 0
                              ? 1
                              : -1,
                        );
                      }
                    }
                  : null,
              child: _picture(member),
            ),
          ),
          if (!noticeInBar && s.captureRestriction != null)
            Positioned(
              top: _controlsVisible ? 60 : 8,
              left: 8,
              right: 8,
              child: Align(
                alignment: Alignment.centerRight,
                child: _viewOnlyNotice(),
              ),
            ),
          if (s.sharing && !_controlsVisible)
            Positioned(
              bottom: 8,
              right: 8,
              child: FilledButton.icon(
                style: _actionStyle(destructive: true),
                onPressed: s.mediaBusy ? null : s.stopSharing,
                icon: const Icon(Icons.stop_circle_outlined),
                label: const Text('停止共享'),
              ),
            ),
          if (_controlsVisible) ...[
            Align(
              alignment: Alignment.topCenter,
              child: Material(
                color: controlsColor,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      if (MediaQuery.sizeOf(context).width < 420 ||
                          (noticeInBar &&
                              multiple &&
                              s.captureRestriction != null &&
                              MediaQuery.sizeOf(context).width < 900))
                        const AppLogo(size: 32)
                      else
                        const Brand(compact: true),
                      const SizedBox(width: 12),
                      Expanded(
                        child: WindowDragArea(
                          child: Text(
                            member.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      iconSlot(
                        Tooltip(
                          message: status.label,
                          child: Icon(
                            status.icon,
                            size: 18,
                            color: status.color,
                          ),
                        ),
                      ),
                      iconSlot(
                        IconButton(
                          tooltip: '查看房间成员',
                          icon: const Icon(Icons.people_outline),
                          onPressed: _showMembers,
                        ),
                      ),
                      iconSlot(
                        IconButton(
                          tooltip: '返回画廊',
                          icon: const Icon(Icons.grid_view_rounded),
                          onPressed: _openGallery,
                        ),
                      ),
                      if (noticeInBar && s.captureRestriction != null)
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: _viewOnlyNotice(),
                        ),
                      iconSlot(ThemeSettingsButton(settings: widget.settings)),
                      const WindowControls(),
                    ],
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Material(
                  color: controlsColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: context.colors.outlineVariant),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (multiple) ...[
                        IconButton(
                          tooltip: '上一路共享',
                          icon: const Icon(Icons.chevron_left),
                          onPressed: () => _step(member, streams, -1),
                        ),
                        PopupMenuButton<String>(
                          borderRadius: iconRadius,
                          tooltip: '选择共享画面',
                          menuPadding: EdgeInsets.zero,
                          onSelected: _openStream,
                          itemBuilder: (_) => [
                            for (final m in streams)
                              RoundedMenuItem(
                                value: m.id,
                                selected: m.id == member.id,
                                child: Text(m.name),
                              ),
                          ],
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 12,
                            ),
                            child: Text(
                              '${streams.indexWhere((m) => m.id == member.id) + 1} / ${streams.length}',
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: '下一路共享',
                          icon: const Icon(Icons.chevron_right),
                          onPressed: () => _step(member, streams, 1),
                        ),
                      ],
                      if (s.sharing)
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: context.colors.error,
                            minimumSize: const Size(64, 48),
                          ),
                          onPressed: s.mediaBusy ? null : s.stopSharing,
                          child: const Text('停止共享'),
                        )
                      else
                        IconButton(
                          tooltip: '共享我的屏幕',
                          icon: const Icon(Icons.screen_share_outlined),
                          onPressed: _canStart ? _share : null,
                        ),
                      IconButton(
                        tooltip: '隐藏观看控件',
                        icon: const Icon(Icons.visibility_off_outlined),
                        onPressed: () =>
                            setState(() => _controlsVisible = false),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tile(Member member) {
    final status = _videoStatus(member);
    final radius = controlRadius;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLowest,
        borderRadius: radius,
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: member.id == s.selfId
              ? context.sharingColor.withValues(alpha: .35)
              : context.colors.outlineVariant,
        ),
      ),
      child: Column(
        children: [
          Container(
            color: context.colors.surface,
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(
              children: [
                Tooltip(
                  message: status.label,
                  child: Icon(status.icon, size: 16, color: status.color),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${member.name}${member.id == s.selfId ? ' · 你的屏幕' : ''}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _openStream(member.id),
                  tooltip: '聚焦观看',
                  icon: Icon(
                    Icons.open_in_full_rounded,
                    size: 16,
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openStream(member.id),
              child: _picture(member),
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolbar(double width, {required bool wide}) {
    // Leave space for a full IPv4 address, copy action and connection status.
    final inset = width >= 800 ? appWindowInset : 16.0;
    final available = width - 2 * inset;
    // Equal side columns keep the three controls centered regardless of address length.
    final stacked = width < 740;
    final buttonWidth = stacked
        ? ((available - 2 * actionGap) / 3).clamp(0.0, 152.0).floorToDouble()
        : ((available - 400) / 3).clamp(104.0, 152.0).floorToDouble();
    final status = _pending
        ? StatusPill(
            '待加入',
            color: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFFFFCA70)
                : const Color(0xFF874600),
            dot: true,
          )
        : StatusPill(s.recovering ? '正在恢复房间' : '已连接', dot: true);
    final statusOnLeft = stacked || width >= 1060;
    final qualityEnabled = !s.sharing && _canStart;
    void toggleMembers() => setState(() => _membersOpen = !_membersOpen);
    final address = Row(
      children: [
        Flexible(
          child: Text(
            s.address,
            key: const ValueKey('room-address'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 14,
            ),
          ),
        ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: '复制房间地址',
          onPressed: _copyAddress,
          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
          padding: const EdgeInsets.all(8),
          icon: Icon(
            Icons.copy_outlined,
            size: 16,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        if (statusOnLeft) ...[const SizedBox(width: 8), status],
      ],
    );
    final quality = SizedBox(
      width: buttonWidth,
      height: actionHeight,
      child: Material(
        key: const ValueKey('quality-action'),
        color: _qualityOpen
            ? context.colors.primaryContainer
            : Colors.transparent,
        shape: controlShape,
        clipBehavior: Clip.antiAlias,
        child: PopupMenuButton<ShareQuality>(
          // Open above the toolbar, leaving the active trigger visible.
          offset: Offset(
            0,
            -(ShareQuality.values.length * actionHeight + actionGap),
          ),
          menuPadding: EdgeInsets.zero,
          borderRadius: controlRadius,
          clipBehavior: Clip.antiAlias,
          enabled: qualityEnabled,
          tooltip: s.captureRestriction ?? (s.sharing ? '停止后可修改画质' : '共享画质'),
          onOpened: () => setState(() => _qualityOpen = true),
          onCanceled: () => setState(() => _qualityOpen = false),
          onSelected: (v) => setState(() {
            _quality = v;
            _qualityOpen = false;
          }),
          itemBuilder: (_) => [
            for (final option in ShareQuality.values)
              RoundedMenuItem(
                value: option,
                selected: option == _quality,
                child: ChoiceMenuLabel(
                  label: option.label,
                  detail: option.detail,
                  selected: option == _quality,
                ),
              ),
          ],
          child: Center(
            child: OptionsLabel(
              _quality.label,
              enabled: qualityEnabled,
              expanded: _qualityOpen,
            ),
          ),
        ),
      ),
    );
    final shareEnabled = s.sharing ? !s.mediaBusy && !_picking : _canStart;
    final share = FilledButton.icon(
      key: const ValueKey('share-screen'),
      style: _actionStyle(destructive: s.sharing, width: buttonWidth),
      onPressed: !shareEnabled
          ? null
          : s.sharing
          ? s.stopSharing
          : _share,
      icon: s.mediaBusy
          ? const SizedBox(
              width: 17,
              height: 17,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : buttonWidth < 132
          ? null
          : Icon(
              s.sharing
                  ? Icons.stop_circle_outlined
                  : Icons.screen_share_outlined,
              size: 19,
            ),
      label: Text(
        s.mediaBusy
            ? '正在处理…'
            : s.sharing
            ? '停止共享'
            : buttonWidth < 104
            ? '共享屏幕'
            : '共享我的屏幕',
      ),
    );
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: wide && _membersOpen ? '收起成员列表' : '查看房间成员',
          child: Semantics(
            selected: wide && _membersOpen,
            child: TextButton.icon(
              key: const ValueKey('members-action'),
              style: actionStyle(width: buttonWidth),
              onPressed: wide ? toggleMembers : _showMembers,
              icon: Icon(
                wide && _membersOpen ? Icons.people : Icons.people_outline,
                size: 18,
              ),
              label: Text(
                buttonWidth < 104 ? '成员' : '成员 (${s.members.length})',
              ),
            ),
          ),
        ),
        const SizedBox(width: actionGap),
        share,
        const SizedBox(width: actionGap),
        quality,
      ],
    );
    return Container(
      key: const ValueKey('room-toolbar'),
      padding: EdgeInsets.symmetric(horizontal: inset, vertical: _barPadding),
      color: context.colors.surfaceContainer,
      child: stacked
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(height: _addressHeight, child: address),
                controls,
              ],
            )
          : Row(
              children: [
                Expanded(child: address),
                controls,
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (!statusOnLeft)
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: status,
                          ),
                        ),
                      if (wide && !kIsWeb && !_pending) ...[
                        const SizedBox(width: actionGap),
                        _leaveButton(width: buttonWidth),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
