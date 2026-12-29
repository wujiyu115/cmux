import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/git/git_conflict_text.dart';

final gitConflictButtonStyle = TextButton.styleFrom(
  minimumSize: const Size(44, 32),
  maximumSize: Size.infinite,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  padding: const EdgeInsets.symmetric(horizontal: 10),
);

class GitConflictEditor extends StatefulWidget {
  const GitConflictEditor({
    super.key,
    required this.controller,
    required this.original,
    required this.base,
    required this.ours,
    required this.theirs,
    required this.onEdited,
  });

  final TextEditingController controller;
  final String original;
  final String base;
  final String ours;
  final String theirs;
  final VoidCallback onEdited;

  @override
  State<GitConflictEditor> createState() => _GitConflictEditorState();
}

class _GitConflictEditorState extends State<GitConflictEditor> {
  final _focus = FocusNode();
  int _view = 0;
  int _index = 0;
  late List<GitConflictBlock> _blocks;

  @override
  void initState() {
    super.initState();
    _parse();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _parse() {
    _blocks = gitConflictBlocks(widget.controller.text);
    if (_index >= _blocks.length) {
      _index = _blocks.isEmpty ? 0 : _blocks.length - 1;
    }
  }

  void _edited() {
    setState(_parse);
    widget.onEdited();
  }

  void _jump(int index) {
    setState(() => _index = index);
    final block = _blocks[index];
    _focus.requestFocus();
    widget.controller.selection = TextSelection.collapsed(offset: block.start);
  }

  void _apply(GitConflictChoice choice) {
    final block = _blocks[_index];
    final result = block.resolve(widget.controller.text, choice);
    widget.controller.value = TextEditingValue(
      text: result,
      selection: TextSelection.collapsed(offset: block.start),
    );
    _edited();
    if (_blocks.isNotEmpty) _jump(_index);
  }

  Widget _views() {
    final l = context.l10n;
    final names = [
      l.scmConflictResult,
      l.scmConflictWorking,
      l.scmConflictBase,
      l.scmConflictOurs,
      l.scmConflictTheirs,
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < names.length; i++)
            TextButton(
              style: gitConflictButtonStyle.copyWith(
                backgroundColor: WidgetStatePropertyAll(
                  _view == i
                      ? Theme.of(context).colorScheme.primaryContainer
                      : null,
                ),
              ),
              onPressed: () => setState(() => _view = i),
              child: Text(names[i]),
            ),
        ],
      ),
    );
  }

  Widget _choices() {
    final l = context.l10n;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          IconButton(
            tooltip: l.scmConflictPrevious,
            icon: const Icon(Icons.chevron_left),
            onPressed: _index == 0 ? null : () => _jump(_index - 1),
          ),
          TextButton(
            style: gitConflictButtonStyle,
            onPressed: () => _jump(_index),
            child: Text(
              '${l.scmConflictBlock} ${_index + 1} / ${_blocks.length}',
            ),
          ),
          IconButton(
            tooltip: l.scmConflictNext,
            icon: const Icon(Icons.chevron_right),
            onPressed: _index + 1 == _blocks.length
                ? null
                : () => _jump(_index + 1),
          ),
          for (final choice in GitConflictChoice.values)
            TextButton(
              style: gitConflictButtonStyle,
              onPressed: () => _apply(choice),
              child: Text(switch (choice) {
                GitConflictChoice.ours => l.scmConflictTakeOurs,
                GitConflictChoice.theirs => l.scmConflictTakeTheirs,
                GitConflictChoice.both => l.scmConflictTakeBoth,
              }),
            ),
        ],
      ),
    );
  }

  Widget _side(String label, String text, Color color) {
    return Expanded(
      child: ColoredBox(
        color: color,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(label, style: TpTextStyles.of(context).mdSemibold),
              Expanded(child: GitConflictReadOnly(text, key: ValueKey(text))),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final block = _blocks.isEmpty ? null : _blocks[_index];
    return LayoutBuilder(
      builder: (context, constraints) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _views(),
            if (_view == 0 && block != null) ...[
              _choices(),
              if (constraints.maxHeight >= 320 && constraints.maxWidth >= 440)
                Expanded(
                  flex: 2,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _side(l.scmConflictOurs, block.ours, cs.primaryContainer),
                      _side(
                        l.scmConflictTheirs,
                        block.theirs,
                        cs.tertiaryContainer,
                      ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 6),
            Expanded(
              flex: 3,
              child: _view == 0
                  ? TextField(
                      controller: widget.controller,
                      focusNode: _focus,
                      expands: true,
                      maxLines: null,
                      minLines: null,
                      textAlignVertical: TextAlignVertical.top,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 14,
                      ),
                      autocorrect: false,
                      enableSuggestions: false,
                      smartDashesType: SmartDashesType.disabled,
                      smartQuotesType: SmartQuotesType.disabled,
                      onChanged: (_) => _edited(),
                      decoration: InputDecoration(
                        border: const OutlineInputBorder(),
                        hintText: l.scmConflictManual,
                        constraints: const BoxConstraints(),
                      ),
                    )
                  : GitConflictReadOnly(
                      [
                        widget.original,
                        widget.base,
                        widget.ours,
                        widget.theirs,
                      ][_view - 1],
                      key: ValueKey(_view),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class GitConflictReadOnly extends StatelessWidget {
  const GitConflictReadOnly(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    primary: false,
    padding: const EdgeInsets.all(6),
    child: SelectableText(
      text.isEmpty ? context.l10n.scmConflictEmptyText : text,
      style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
    ),
  );
}
