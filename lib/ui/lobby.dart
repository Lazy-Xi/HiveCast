import 'package:material_ui/material_ui.dart';

import '../core/protocol.dart';
import '../core/settings.dart';
import '../session/session_controller.dart';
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
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(onPressed: _save, child: const Text('保存')),
    ],
  );
}

class _LobbyState extends State<Lobby> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _room;
  final _ip = TextEditingController();
  final _port = TextEditingController(text: '$defaultPort');
  bool _create = false, _loading = true, _advanced = false;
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
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('无法读取网卡，请检查网络后重试')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _room.dispose();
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
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
          child: Row(
            children: [
              if (MediaQuery.sizeOf(context).width < 600)
                const AppLogo(size: 40)
              else
                const Brand(),
              const SizedBox(width: 12),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _deviceName(),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(appWindowInset),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: LayoutBuilder(
                  builder: (context, size) {
                    if (size.maxWidth < 560 || size.maxHeight < 260) {
                      return SingleChildScrollView(
                        child: _connectionPanel(compact: true),
                      );
                    }
                    return _connectionPanel();
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _card({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(24),
  }) => Container(
    key: const ValueKey('connection-panel'),
    padding: padding,
    decoration: BoxDecoration(
      color: context.colors.surface.withValues(alpha: .65),
      borderRadius: BorderRadius.circular(appCornerRadius),
      border: Border.all(color: context.colors.outlineVariant),
    ),
    child: Material(type: MaterialType.transparency, child: child),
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

  Widget _deviceName() => MouseRegion(
    key: const ValueKey('device-name'),
    onEnter: (_) => setState(() => _nameHovered = true),
    onExit: (_) => setState(() => _nameHovered = false),
    child: Tooltip(
      message: '修改设备名称',
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onFocusChange: (value) => setState(() => _nameFocused = value),
        onTap: widget.session.busy ? null : _renameDevice,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: SizedBox(
            height: 48,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    widget.settings.deviceName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.colors.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Opacity(
                  opacity: _nameHovered || _nameFocused ? 1 : 0,
                  child: Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _connectionPanel({bool compact = false}) => _card(
    padding: EdgeInsets.all(compact ? 12 : 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (!compact)
              Expanded(
                child: Text(
                  _create ? '开启一场共鸣' : '进入同一个视野',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -.5,
                  ),
                ),
              ),
            if (!compact) const SizedBox(width: 16),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: context.colors.surfaceContainerLow,
                border: Border.all(color: context.colors.outlineVariant),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [_mode(false), _mode(true)],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_create) ...[
          _label('房间名称'),
          TextFormField(
            key: const ValueKey('room-name'),
            controller: _room,
            enabled: !widget.session.busy,
            maxLength: 64,
            decoration: const InputDecoration(
              hintText: '给这个空间取个名字',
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
                              borderRadius: BorderRadius.circular(6),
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
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topRight,
              child: _advanced
                  ? Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: SizedBox(
                        width: compact ? 92 : 144,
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
                                prefixIcon: Icon(
                                  Icons.numbers_rounded,
                                  size: 20,
                                ),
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
        const SizedBox(height: 8),
        if (compact) const SizedBox(height: 12) else const Spacer(),
        Row(
          children: [
            Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(13),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: BorderRadius.circular(13),
                hoverColor: context.colors.primary.withValues(alpha: .08),
                focusColor: Colors.transparent,
                splashColor: context.colors.primary.withValues(alpha: .1),
                onTap: () => setState(() => _advanced = !_advanced),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        color: context.colors.onSurfaceVariant,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '高级设置',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 10),
                      AnimatedRotation(
                        turns: _advanced ? .5 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: Icon(
                          Icons.expand_more_rounded,
                          color: context.colors.onSurfaceVariant,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Spacer(),
            SizedBox(
              width: compact ? 124 : 160,
              height: 48,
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
                      const SizedBox(width: 10),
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
    ),
  );

  Widget _addressSelector() => LayoutBuilder(
    builder: (context, constraints) => FormField<String>(
      key: ValueKey(_selected),
      initialValue: _selected,
      validator: (v) => v == null ? '没有可用地址，请连接局域网后刷新' : null,
      builder: (field) => PopupMenuButton<String>(
        key: const ValueKey('local-address'),
        tooltip: '选择本机网卡地址',
        enabled: !widget.session.busy && !_loading && _addresses.isNotEmpty,
        position: PopupMenuPosition.under,
        constraints: BoxConstraints(
          minWidth: constraints.maxWidth,
          maxWidth: constraints.maxWidth,
          maxHeight: 260,
        ),
        color: context.colors.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: context.colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        onSelected: (value) {
          field.didChange(value);
          setState(() => _selected = value);
        },
        itemBuilder: (_) => [
          for (final address in _addresses)
            PopupMenuItem(
              value: address.ip,
              child: Text(
                '${address.ip}  ·  ${address.interfaceName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        child: InputDecorator(
          decoration: InputDecoration(
            errorText: field.errorText,
            prefixIcon: const Icon(Icons.router_outlined, size: 20),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _addresses
                          .where((a) => a.ip == _selected)
                          .map((a) => '${a.ip}  ·  ${a.interfaceName}')
                          .firstOrNull ??
                      (_loading ? '正在读取网卡…' : '请选择网卡地址'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.expand_more_rounded,
                size: 20,
                color: context.colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text,
      style: TextStyle(color: context.colors.onSurfaceVariant, fontSize: 12),
    ),
  );
  Widget _mode(bool create) => InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: widget.session.busy ? null : () => _switchMode(create),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        color: _create == create
            ? context.colors.secondaryContainer
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        create ? '创建房间' : '加入房间',
        style: TextStyle(
          fontSize: 12,
          color: _create == create
              ? context.colors.onSecondaryContainer
              : context.colors.onSurfaceVariant,
          fontWeight: _create == create ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    ),
  );
}
