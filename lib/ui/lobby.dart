import 'package:material_ui/material_ui.dart';

import '../core/protocol.dart';
import '../core/settings.dart';
import '../session/session_controller.dart';
import 'address_menu.dart';
import 'desktop_frame.dart';
import 'style.dart';

class Lobby extends StatefulWidget {
  const Lobby({super.key, required this.session, required this.settings});
  final SessionController session;
  final AppSettings settings;
  @override
  State<Lobby> createState() => _LobbyState();
}

class _DeviceNameDialog extends StatefulWidget {
  const _DeviceNameDialog({required this.name});
  final String name;
  @override
  State<_DeviceNameDialog> createState() => _DeviceNameDialogState();
}

class _DeviceNameDialogState extends State<_DeviceNameDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _controller;
  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.name);
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.name.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, _controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('修改设备名称'),
    content: SizedBox(
      width: 320,
      child: Form(
        key: _form,
        child: TextFormField(
          key: const ValueKey('device-name-editor'),
          controller: _controller,
          autofocus: true,
          maxLength: 32,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(
            hintText: '为设备取个名字',
            counterText: '',
          ),
          validator: (value) =>
              value == null || value.trim().isEmpty ? '请输入设备名称' : null,
          onFieldSubmitted: (_) => _save(),
        ),
      ),
    ),
    actions: [
      TextButton(
        style: dialogActionStyle,
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        style: dialogActionStyle,
        onPressed: _save,
        child: const Text('保存'),
      ),
    ],
  );
}

class _LobbyState extends State<Lobby> {
  final _notice = AppNotice();
  final _form = GlobalKey<FormState>();
  late final TextEditingController _room;
  final _ip = TextEditingController();
  final _port = TextEditingController(text: '$defaultPort');
  bool _create = false, _loading = true, _advanced = false;
  bool _addressMenuOpen = false;
  bool _nameHovered = false, _nameFocused = false;
  List<LocalAddress> _addresses = [];
  String? _selected;

  @override
  void initState() {
    super.initState();
    _room = TextEditingController(text: widget.settings.roomName);
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    try {
      final addresses = await LocalAddress.list();
      if (!mounted) return;
      setState(() {
        _addresses = addresses;
        if (!addresses.any((a) => a.ip == _selected)) {
          _selected = addresses.firstOrNull?.ip;
        }
      });
    } catch (_) {
      if (mounted) {
        _notice.show(context, '无法读取网卡，请检查网络后重试', error: true);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _room.dispose();
    _notice.dismiss();
    _ip.dispose();
    _port.dispose();
    super.dispose();
  }

  void _switchMode(bool create) {
    if (widget.session.busy || create == _create) return;
    widget.session.clearError();
    setState(() => _create = create);
  }

  Future<void> _submit() async {
    if (widget.session.busy) return;
    final port = int.tryParse(_port.text);
    if (port == null || port < 1024 || port > 65535) {
      setState(() => _advanced = true);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _form.currentState?.validate(),
      );
      return;
    }
    if (!_form.currentState!.validate()) return;
    final address = _create
        ? RoomAddress(_selected!, port)
        : RoomAddress.tryParse(_ip.text, fallbackPort: port)!;
    final name = widget.settings.deviceName;
    final roomName = _create ? _room.text.trim() : null;
    final create = _create;
    await widget.settings.flush();
    if (!mounted) return;
    await widget.session.connect(
      ip: address.ip,
      port: address.port,
      name: name,
      create: create,
      roomName: roomName,
    );
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: WindowDragArea(
                  child: SizedBox(
                    height: MediaQuery.sizeOf(context).width >= 760 ? 72 : 56,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Brand(
                          compact: MediaQuery.sizeOf(context).width < 600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const WindowControls(),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: LayoutBuilder(
            builder: (context, size) {
              final split = size.maxWidth >= 760;
              final compact = size.maxWidth < 500;
              final scaled = MediaQuery.textScalerOf(context).scale(15) > 15;
              final panel = _connectionPanel(
                compact: compact,
                scrollFields: !split || scaled || size.maxHeight < 420,
                showTabs: !split,
              );
              if (!split) {
                return Center(
                  child: Padding(
                    padding: EdgeInsets.all(compact ? 16 : 24),
                    child: ConstrainedBox(
                      key: const ValueKey('connection-panel'),
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        children: [
                          Expanded(child: panel),
                          const SizedBox(height: 8),
                          _preferences(),
                        ],
                      ),
                    ),
                  ),
                );
              }

              final nav = Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _mode(false),
                    const SizedBox(height: 8),
                    _mode(true),
                  ],
                ),
              );
              final form = Padding(
                // HiveSans at 22 px leaves 7 px more above the glyphs than on the left.
                padding: const EdgeInsets.fromLTRB(24, 17, 24, 24),
                child: KeyedSubtree(
                  key: const ValueKey('connection-panel'),
                  child: panel,
                ),
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 208,
                    child: Material(
                      color: context.colors.surfaceContainer,
                      child: size.maxHeight < 260 || scaled
                          ? SingleChildScrollView(
                              child: Column(
                                children: [
                                  nav,
                                  Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: _preferences(),
                                  ),
                                ],
                              ),
                            )
                          : Column(
                              children: [
                                nav,
                                const Spacer(),
                                const Divider(height: 1),
                                Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: _preferences(),
                                ),
                              ],
                            ),
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: form),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
  Future<void> _renameDevice() async {
    if (widget.session.busy) return;
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _DeviceNameDialog(name: widget.settings.deviceName),
    );
    if (name == null || !mounted) return;
    setState(() {
      widget.settings.updateDeviceName(name);
      if (!widget.settings.hasCustomRoomName) {
        _room.text = widget.settings.roomName;
      }
    });
    await widget.settings.flush();
  }

  Widget _preferences() => Row(
    children: [
      Expanded(child: _deviceName()),
      IconButton(
        tooltip: '设置',
        onPressed: _showSettings,
        icon: const Icon(Icons.settings_outlined, size: 21),
      ),
    ],
  );

  Future<void> _showSettings() async {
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
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              selected: widget.settings.themeMode == option.key,
              leading: Icon(switch (option.key) {
                ThemeMode.light => Icons.light_mode_outlined,
                ThemeMode.dark => Icons.dark_mode_outlined,
                ThemeMode.system => Icons.brightness_auto_outlined,
              }),
              title: Text(option.value),
              trailing: widget.settings.themeMode == option.key
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.pop(context, option.key),
            ),
        ],
      ),
    );
    if (mode == null || !mounted) return;
    widget.settings.updateThemeMode(mode);
    await widget.settings.flush();
  }

  Widget _deviceName() {
    final name = widget.settings.deviceName;
    final compact = MediaQuery.sizeOf(context).width < 760;
    return MouseRegion(
      key: const ValueKey('device-name'),
      onEnter: (_) => setState(() => _nameHovered = true),
      onExit: (_) => setState(() => _nameHovered = false),
      child: Tooltip(
        message: '$name · 修改设备名称',
        child: InkWell(
          borderRadius: iconRadius,
          onFocusChange: (value) => setState(() => _nameFocused = value),
          onTap: widget.session.busy ? null : _renameDevice,
          child: Container(
            height: compact ? 48 : 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.colors.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Opacity(
                  opacity: _nameHovered || _nameFocused || compact ? 1 : 0,
                  child: Icon(
                    Icons.edit_outlined,
                    size: 16,
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _connectionPanel({
    required bool compact,
    required bool scrollFields,
    required bool showTabs,
  }) {
    final fields = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTabs) ...[
          Row(
            children: [
              Expanded(child: _mode(false)),
              const SizedBox(width: 6),
              Expanded(child: _mode(true)),
            ],
          ),
          const SizedBox(height: 24),
        ],
        Text(
          _create ? '设置本机房间' : '连接到房间',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Text(
          _create ? '创建后，将本机地址发给同一局域网内的成员。' : '输入房主提供的地址。加入后可自行开启屏幕共享。',
          style: TextStyle(color: context.colors.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        if (_create) ...[
          _label('房间名称'),
          TextFormField(
            key: const ValueKey('room-name'),
            controller: _room,
            enabled: !widget.session.busy,
            maxLength: 64,
            decoration: const InputDecoration(
              hintText: '输入房间名称',
              counterText: '',
              prefixIcon: Icon(Icons.meeting_room_outlined, size: 20),
            ),
            onChanged: widget.settings.updateRoomName,
            validator: (v) => v == null || v.trim().isEmpty ? '请输入房间名称' : null,
          ),
          const SizedBox(height: 8),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_create)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          Text(
                            '本机网卡地址',
                            style: TextStyle(
                              color: context.colors.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                          const Spacer(),
                          Tooltip(
                            message: '刷新网卡地址',
                            child: InkWell(
                              borderRadius: iconRadius,
                              onTap: _loading || widget.session.busy
                                  ? null
                                  : _refresh,
                              child: Padding(
                                padding: EdgeInsets.symmetric(horizontal: 4),
                                child: Icon(
                                  Icons.refresh_rounded,
                                  size: 18,
                                  color: context.colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    _label('主机地址'),
                  if (_create)
                    _addressSelector()
                  else
                    TextFormField(
                      key: const ValueKey('host-address'),
                      controller: _ip,
                      enabled: !widget.session.busy,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        hintText: '192.168.1.12',
                        prefixIcon: Icon(Icons.lan_outlined, size: 20),
                      ),
                      validator: (v) => RoomAddress.tryParse(v ?? '') != null
                          ? null
                          : '请输入有效的 IPv4 地址',
                    ),
                ],
              ),
            ),
            AnimatedSize(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topRight,
              child: _advanced
                  ? Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: SizedBox(
                        width: compact ? 102 : 144,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _label('信令端口'),
                            TextFormField(
                              key: const ValueKey('signal-port'),
                              controller: _port,
                              enabled: !widget.session.busy,
                              keyboardType: TextInputType.number,
                              onFieldSubmitted: (_) => _submit(),
                              decoration: const InputDecoration(
                                prefixIcon: SizedBox.shrink(),
                                prefixIconConstraints: BoxConstraints.tightFor(
                                  width: 12,
                                  height: actionHeight,
                                ),
                                contentPadding: EdgeInsets.only(right: 12),
                              ),
                              validator: (v) {
                                final value = int.tryParse(v ?? '');
                                return value == null ||
                                        value < 1024 ||
                                        value > 65535
                                    ? '1024–65535'
                                    : null;
                              },
                            ),
                          ],
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: scrollFields ? SingleChildScrollView(child: fields) : fields,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Semantics(
              expanded: _advanced,
              child: OutlinedButton(
                style: actionStyle(width: compact ? 124 : 160),
                onPressed: () => setState(() => _advanced = !_advanced),
                child: OptionsLabel('高级设置', expanded: _advanced),
              ),
            ),
            const Spacer(),
            SizedBox(
              width: compact ? 124 : 160,
              height: actionHeight,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  maximumSize: const Size(double.infinity, 48),
                  padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 24),
                  textStyle: const TextStyle(
                    fontFamily: appFontFamily,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: widget.session.busy ? null : _submit,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.session.busy) ...[
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      widget.session.busy
                          ? '正在连接…'
                          : _create
                          ? '创建房间'
                          : '加入房间',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _addressSelector() => LayoutBuilder(
    builder: (context, constraints) {
      final size = MediaQuery.sizeOf(context);
      final menu = AddressMenu(
        addresses: _addresses,
        selected: _selected,
        width: constraints.maxWidth,
      );
      final menuHeight = menu.height;
      final above = size.width >= 760 && size.height < 420 + menuHeight;
      return FormField<String>(
        key: ValueKey(_selected),
        initialValue: _selected,
        validator: (v) => v == null ? '没有可用地址，请连接局域网后刷新' : null,
        builder: (field) => PopupMenuButton<String>(
          key: const ValueKey('local-address'),
          tooltip: '选择本机网卡地址',
          enabled: !widget.session.busy && !_loading && _addresses.isNotEmpty,
          position: above ? PopupMenuPosition.over : PopupMenuPosition.under,
          offset: Offset(0, above ? -menuHeight - actionGap : actionGap),
          menuPadding: EdgeInsets.zero,
          onOpened: () => setState(() => _addressMenuOpen = true),
          onCanceled: () => setState(() => _addressMenuOpen = false),
          constraints: BoxConstraints(
            minWidth: constraints.maxWidth,
            maxWidth: constraints.maxWidth,
            maxHeight: menuHeight,
          ),
          borderRadius: controlRadius,
          clipBehavior: Clip.antiAlias,
          onSelected: (value) {
            field.didChange(value);
            setState(() {
              _selected = value;
              _addressMenuOpen = false;
            });
          },
          itemBuilder: (_) => [menu],
          child: InputDecorator(
            decoration: InputDecoration(
              errorText: field.errorText,
              fillColor: _addressMenuOpen
                  ? context.colors.primaryContainer
                  : null,
              prefixIconConstraints: BoxConstraints.tightFor(
                width: constraints.maxWidth < 280 ? 12 : actionHeight,
                height: actionHeight,
              ),
              prefixIcon: constraints.maxWidth < 280
                  ? const SizedBox.shrink()
                  : const Icon(Icons.router_outlined, size: 20),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 0,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _addresses
                            .where((a) => a.ip == _selected)
                            .map(
                              (a) => constraints.maxWidth < 280
                                  ? a.ip
                                  : '${a.ip}  ·  ${a.interfaceName}',
                            )
                            .firstOrNull ??
                        (_loading ? '正在读取网卡…' : '请选择网卡地址'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedRotation(
                  turns: _addressMenuOpen ? .5 : 0,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  child: Icon(
                    Icons.expand_more_rounded,
                    size: 18,
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text,
      style: TextStyle(color: context.colors.onSurfaceVariant, fontSize: 12),
    ),
  );
  Widget _mode(bool create) {
    final selected = _create == create;
    return Semantics(
      key: ValueKey(create ? 'nav-create' : 'nav-join'),
      selected: selected,
      button: true,
      child: Material(
        color: selected ? context.colors.primaryContainer : Colors.transparent,
        borderRadius: controlRadius,
        child: InkWell(
          borderRadius: controlRadius,
          onTap: widget.session.busy ? null : () => _switchMode(create),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Icon(
                  create ? Icons.add_rounded : Icons.login_rounded,
                  size: 20,
                  color: selected
                      ? context.colors.primary
                      : context.colors.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    create ? '创建房间' : '加入房间',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected
                          ? context.colors.onPrimaryContainer
                          : context.colors.onSurfaceVariant,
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
}
