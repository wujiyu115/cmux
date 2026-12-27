part of 'mobile_workbench.dart';

class _MobileFileEditor extends StatefulWidget {
  const _MobileFileEditor({
    required this.host,
    required this.name,
    required this.text,
    required this.version,
  });
  final _MobileWorkbenchState host;
  final String name, text;
  final int version;
  @override
  State<_MobileFileEditor> createState() => _MobileFileEditorState();
}

class _MobileFileEditorState extends State<_MobileFileEditor> {
  late final _controller = TextEditingController(text: widget.text);
  bool _saving = false, _error = false;
  late final int _generation;

  @override
  void initState() {
    super.initState();
    _generation = widget.host.client.state.connectGeneration;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = false;
    });
    try {
      if (_generation != widget.host.client.state.connectGeneration) {
        throw StateError('Preview expired');
      }
      final result = await widget.host.call('save', {
        'version': widget.version,
        'text': _controller.text,
      });
      if (result['saved'] != true) throw StateError('Save rejected');
      if (mounted) Navigator.pop(context, true);
    } on Object {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (popped, _) async {
        if (popped || _saving) return;
        if (_controller.text != widget.text &&
            !await widget.host.confirm(l.mobileDiscardEdit, widget.name)) {
          return;
        }
        if (context.mounted) Navigator.pop(context, false);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.name),
          actions: [
            IconButton(
              icon: const Icon(Icons.copy_outlined),
              tooltip: l.editorCopy,
              onPressed: () =>
                  Clipboard.setData(ClipboardData(text: _controller.text)),
            ),
            TextButton(onPressed: _saving ? null : _save, child: Text(l.save)),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (_error)
                Padding(
                  padding: const EdgeInsets.all(MobileLayout.inset),
                  child: Text(
                    l.mobileSaveError,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (_saving) const LinearProgressIndicator(),
              Expanded(
                child: TextField(
                  controller: _controller,
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  autofocus: true,
                  readOnly: _saving,
                  autocorrect: false,
                  enableSuggestions: false,
                  smartDashesType: SmartDashesType.disabled,
                  smartQuotesType: SmartQuotesType.disabled,
                  textAlignVertical: TextAlignVertical.top,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 15),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    contentPadding: MobileLayout.pagePadding,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
