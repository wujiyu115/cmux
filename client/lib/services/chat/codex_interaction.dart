/// A single server request may contain several questions. Only the current
/// question is exposed to the UI. A reply goes on the wire once, when every
/// question has been answered or the user cancels the whole request.
class CodexInteraction {
  CodexInteraction.approval(Map<String, Object?> dialog) : _dialogs = [dialog];
  CodexInteraction._(this._dialogs);

  final List<Map<String, Object?>> _dialogs;
  final _answers = <String, Object?>{};
  Map<String, Object?>? result;
  Map<String, Object?> get current => _dialogs.first;

  static CodexInteraction? questions(String token, Object? questions) {
    if (questions is! List || questions.isEmpty) return null;
    final dialogs = <Map<String, Object?>>[];
    final seen = <String>{};
    for (final q in questions) {
      if (q is! Map || q['isSecret'] == true) return null;
      final id = q['id'];
      final text = q['question'];
      if (id is! String || !seen.add(id) || text is! String || text.isEmpty) {
        return null;
      }
      final choices = <String, String>{};
      if (q['options'] case final List options) {
        for (final option in options.whereType<Map>()) {
          final label = option['label'];
          if (label is String && label.isNotEmpty) {
            choices[label] = option['description']?.toString() ?? '';
          }
        }
      }
      dialogs.add({
        'id': '$token-${dialogs.length}',
        'questionId': id,
        'method': choices.isEmpty ? 'input' : 'select',
        'title': q['header'] as String? ?? '',
        'message': [
          text,
          for (final choice in choices.entries)
            if (choice.value.isNotEmpty) '${choice.key} — ${choice.value}',
        ].join('\n'),
        if (choices.isNotEmpty) 'options': choices.keys.toList(),
        if (q['isOther'] == true) 'allowOther': true,
      });
    }
    return CodexInteraction._(dialogs);
  }

  bool answer(String? token, String value, {required bool cancel}) {
    if (token != current['id']) return false;
    if (current['method'] == 'confirm') {
      if (!cancel && value != 'true' && value != 'false') return false;
      result = {'decision': !cancel && value == 'true' ? 'accept' : 'decline'};
    } else if (cancel) {
      result = {'answers': <String, Object?>{}};
    } else {
      if (value.trim().isEmpty) return false;
      final choices = current['options'];
      if (choices is List &&
          current['allowOther'] != true &&
          !choices.contains(value)) {
        return false;
      }
      _answers[current['questionId'] as String] = {
        'answers': [value],
      };
      _dialogs.removeAt(0);
      if (_dialogs.isEmpty) result = {'answers': _answers};
    }
    return true;
  }
}
