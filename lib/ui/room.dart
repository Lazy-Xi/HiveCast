import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../core/protocol.dart';
import '../session/media_hub.dart';
import '../session/session_controller.dart';
import 'screen_picker.dart';
import 'style.dart';

class Room extends StatefulWidget {
  const Room({super.key, required this.session});
  final SessionController session;
  @override
  State<Room> createState() => _RoomState();
}

class _RoomState extends State<Room> {
  String? _focused;
  bool _picking = false;
  ShareQuality _quality = ShareQuality.balanced;
  SessionController get s => widget.session;

  Future<void> _share() async {
    if (_picking || s.mediaBusy) return;
    if (Platform.isAndroid) {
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
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.isHost ? '结束房间' : '离开'),
          ),
          FilledButton(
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
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('房间地址已复制'), duration: Duration(seconds: 2)),
    );
  }

  ButtonStyle _actionStyle({bool destructive = false}) =>
      FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        maximumSize: const Size(double.infinity, 52),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        backgroundColor: destructive ? context.colors.errorContainer : null,
        foregroundColor: destructive ? context.colors.onErrorContainer : null,
      );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !Platform.isAndroid,
    onPopInvokedWithResult: (popped, _) {
      if (popped) return;
      if (_focused != null) {
        setState(() => _focused = null);
      } else {
        _leave();
      }
    },
    child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            setState(() => _focused = null),
      },
      child: Focus(
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1000;
            final streams = s.members.where((m) => m.sharing).toList();
            final focus = streams.where((m) => m.id == _focused).firstOrNull;
            return Column(
              children: [
                _header(),
                const Divider(height: 1),
                Expanded(
                  child: Row(
                    children: [
                      if (wide) SizedBox(width: 240, child: _members()),
                      if (wide) const VerticalDivider(width: 1),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.all(wide ? 26 : 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  if (streams.isNotEmpty)
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            focus == null
                                                ? '共享工作台'
                                                : '${focus.name} 的屏幕',
                                            style: const TextStyle(
                                              fontSize: 23,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            '${streams.length} 路屏幕共享中 · 点击画面可聚焦观看',
                                            style: TextStyle(
                                              color: context
                                                  .colors
                                                  .onSurfaceVariant,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    const Spacer(),
                                  if (!wide)
                                    IconButton(
                                      onPressed: () => showModalBottomSheet(
                                        context: context,
                                        showDragHandle: true,
                                        builder: (_) => SizedBox(
                                          height: 420,
                                          child: _members(),
                                        ),
                                      ),
                                      tooltip: '查看房间成员',
                                      icon: const Icon(Icons.people_outline),
                                    ),
                                  if (focus != null)
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          setState(() => _focused = null),
                                      icon: const Icon(
                                        Icons.grid_view_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('返回画廊'),
                                    ),
                                  if (streams.isNotEmpty &&
                                      focus == null &&
                                      wide)
                                    StatusPill(
                                      '画廊视图',
                                      color: context.colors.onSurfaceVariant,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 24),
                              Expanded(
                                child: streams.isEmpty
                                    ? _empty()
                                    : focus != null
                                    ? _tile(focus, focused: true)
                                    : _gallery(streams),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                _toolbar(constraints.maxWidth),
              ],
            );
          },
        ),
      ),
    ),
  );
  Widget _header() => SizedBox(
    height: appHeaderHeight,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: appWindowInset),
      child: Row(
        children: [
          if (MediaQuery.sizeOf(context).width >= 600)
            const Brand()
          else
            const AppLogo(size: 32),
          const SizedBox(width: 24),
          Expanded(
            child: Text(
              s.roomName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            onPressed: _leave,
            key: const ValueKey('leave-room'),
            style: _actionStyle(destructive: true),
            label: Text(s.isHost ? '结束房间' : '离开房间'),
            icon: const Icon(Icons.logout_rounded, size: 19),
          ),
        ],
      ),
    ),
  );
  Widget _members() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 28, 22, 20),
        child: Row(
          children: [
            const SectionLabel('房间成员'),
            const Spacer(),
            Text(
              '${s.members.length}',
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
          itemCount: s.members.length,
          separatorBuilder: (_, _) => const SizedBox(height: 5),
          itemBuilder: (context, i) {
            final member = s.members[i];
            final me = member.id == s.selfId;
            final outgoing = s.media?.errors[(s.selfId, member.id)];
            final incoming = s.media?.errors[(member.id, s.selfId)];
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
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color:
                          (member.sharing
                                  ? context.sharingColor
                                  : context.colors.primary)
                              .withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      member.sharing
                          ? Icons.screen_share_outlined
                          : Icons.computer_rounded,
                      size: 17,
                      color: member.sharing
                          ? context.sharingColor
                          : context.colors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${member.name}${me ? '（你）' : ''}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          messages.isNotEmpty
                              ? messages.join('\n')
                              : '${member.id == s.hostId ? '主机 · ' : ''}${member.sharing ? '正在共享' : '仅观看'}',
                          maxLines: messages.isEmpty ? 2 : null,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            color: messages.isNotEmpty
                                ? context.colors.tertiary
                                : member.sharing
                                ? context.sharingColor
                                : context.colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (member.sharing)
                    Icon(Icons.circle, size: 5, color: context.sharingColor),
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
          Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              color: context.colors.primary.withValues(alpha: .06),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(
                color: context.colors.primary.withValues(alpha: .13),
              ),
            ),
            child: Icon(
              Icons.connected_tv_rounded,
              size: 46,
              color: context.colors.primary,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            '暂无共享画面',
            style: TextStyle(
              color: context.colors.onSurfaceVariant,
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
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

  Widget _tile(Member member, {bool focused = false}) {
    final renderer = s.media?.rendererFor(member.id);
    final error = s.media?.errors[(member.id, s.selfId)];
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(17),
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
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Row(
              children: [
                Icon(Icons.circle, size: 6, color: context.sharingColor),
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
                  onPressed: () =>
                      setState(() => _focused = focused ? null : member.id),
                  tooltip: focused ? '返回画廊' : '聚焦观看',
                  icon: Icon(
                    focused
                        ? Icons.close_fullscreen_rounded
                        : Icons.open_in_full_rounded,
                    size: 16,
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: GestureDetector(
              onDoubleTap: () =>
                  setState(() => _focused = focused ? null : member.id),
              onTap: focused
                  ? null
                  : () => setState(() => _focused = member.id),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (renderer != null && renderer.srcObject != null)
                    RTCVideoView(
                      renderer,
                      objectFit:
                          RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
                      mirror: false,
                    ),
                  if (renderer == null ||
                      renderer.srcObject == null ||
                      error != null)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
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
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolbar(double width) {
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
        const SizedBox(width: 8),
        if (width >= 650)
          StatusPill(s.recovering ? '正在恢复房间' : '已连接', dot: true),
      ],
    );
    final quality = PopupMenuButton<ShareQuality>(
      color: context.colors.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: context.colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      initialValue: _quality,
      enabled: !s.sharing && !s.mediaBusy,
      tooltip: s.sharing ? '停止后可修改画质' : '共享画质',
      onSelected: (v) => setState(() => _quality = v),
      itemBuilder: (_) => [
        for (final quality in ShareQuality.values)
          PopupMenuItem(
            value: quality,
            child: Text('${quality.label}  ·  ${quality.detail}'),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            Icon(
              Icons.tune_rounded,
              size: 17,
              color: context.colors.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Text(
              _quality.label,
              style: TextStyle(
                fontSize: 12,
                color: context.colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 5),
            Icon(
              Icons.expand_more,
              size: 16,
              color: context.colors.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
    final share = FilledButton.icon(
      key: const ValueKey('share-screen'),
      style: _actionStyle(destructive: s.sharing),
      onPressed: s.mediaBusy || _picking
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
            : '共享我的屏幕',
      ),
    );
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: width >= 1000 ? 28 : 16,
        vertical: 16,
      ),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainer,
        border: Border(top: BorderSide(color: context.colors.outlineVariant)),
      ),

      child: width < 600
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                address,
                Row(children: [quality, const Spacer(), share]),
              ],
            )
          : Row(
              children: [
                Expanded(child: address),
                const SizedBox(width: 12),
                quality,
                const SizedBox(width: 12),
                share,
              ],
            ),
    );
  }
}
