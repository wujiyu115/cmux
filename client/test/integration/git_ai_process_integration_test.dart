@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_ai_service.dart';

void main() {
  // Use a local UTF-8 stdin/stdout filter. No Pi session, network, or model.
  test(
    'commit message runner sends multiline UTF-8 without shell expansion',
    () async {
      const content =
          '修复文本处理\n\n'
          r'$(echo hello) & %PATH% <file> "quoted"'
          '\n';
      final result = await const GitAiPiProcessRunner().run(
        executable: 'git',
        arguments: ['stripspace'],
        stdinText: content,
        timeout: const Duration(seconds: 10),
        cancelToken: GitAiCancelToken(),
      );
      expect(result.exitCode, 0);
      expect(result.stdout, content);
      expect(result.timedOut, isFalse);
      expect(result.cancelled, isFalse);
    },
  );

  test('commit message runner drains stdout after the output cap', () async {
    final result = await const GitAiPiProcessRunner(maxOutputChars: 120).run(
      executable: 'git',
      arguments: ['stripspace'],
      stdinText: 'abcdef\n' * 30000,
      timeout: const Duration(seconds: 10),
      cancelToken: GitAiCancelToken(),
    );
    expect(result.exitCode, 0);
    expect(result.stdout, ('abcdef\n' * 20).substring(0, 120));
  });
}
