import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/settings.dart';
import '../session/session_controller.dart';
import 'room.dart';
import 'style.dart';
import 'browser_icon.dart';
import '../core/browser_kind.dart';

String? participantNameError(String? value) {
  final name = value?.trim() ?? '';
  if (name.isEmpty) return '请输入参与名称';
  if (name.length > 32) return '参与名称过长，请缩短后重试';
  return null;
}

class WebJoinDialog extends StatefulWidget {
  const WebJoinDialog({
    super.key,
    required this.address,
    required this.settings,
    required this.initialName,
    this.onNameChanged,
    required this.onJoin,
    this.message,
    this.fetchPreview,
    this.browser = BrowserKind.other,
  });

  final AppSettings settings;
  final Future<Map<String, dynamic>> Function()? fetchPreview;
  final BrowserKind browser;
  final String address;
  final String initialName;
  final ValueChanged<String>? onNameChanged;
  final String? message;
  final Future<void> Function(String name) onJoin;

  @override
  State<WebJoinDialog> createState() => _WebJoinDialogState();
}

class _WebJoinDialogState extends State<WebJoinDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initialName)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initialName.length,
    );
  bool _joining = false;
  bool _attempted = false;
  late final _preview = SessionController()..address = widget.address;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.fetchPreview != null) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (!_joining) {
      try {
        final data = await widget.fetchPreview!().timeout(
          const Duration(seconds: 5),
        );
        if (mounted) _preview.updatePreview(data);
      } catch (_) {
        if (mounted) _preview.updatePreview(null);
      }
    }
    if (mounted) _timer = Timer(const Duration(seconds: 3), _refresh);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _preview.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_joining || !_form.currentState!.validate()) return;
    setState(() {
      _joining = true;
      _attempted = true;
    });
    try {
      await widget.onJoin(_name.text.trim());
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListenableBuilder(
      listenable: _preview,
      builder: (_, dialog) => Room(
        session: _preview,
        settings: widget.settings,
        joinDialog: dialog,
      ),
      child: Dialog(
        insetPadding: const EdgeInsets.all(16),
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '加入房间',
                  style: Theme.of(context).dialogTheme.titleTextStyle,
                ),
                const SizedBox(height: 6),
                Text(
                  '确认你在房间中显示的名称',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  '参与名称',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _name,
                  onChanged: widget.onNameChanged,
                  autofillHints: const [AutofillHints.nickname],
                  autofocus: true,
                  readOnly: _joining,
                  maxLength: 32,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    hintText: '输入房间内显示的名称',
                    counterText: '',
                    prefixIcon: BrowserIcon(widget.browser, size: 19),
                  ),
                  validator: participantNameError,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  onFieldSubmitted: (_) => _submit(),
                ),
                if (_attempted && !_joining && widget.message != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    widget.message!,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ],
                const SizedBox(height: 24),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    key: const ValueKey('submit-name'),
                    style: dialogActionStyle,
                    onPressed: _joining ? null : _submit,
                    child: _joining
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('加入房间'),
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
