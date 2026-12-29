import 'package:teampilot/services/git/git_command_runner.dart';

const revisionHead = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const revisionOther = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const revisionBase = 'cccccccccccccccccccccccccccccccccccccccc';

class RevisionRunner implements GitCommandRunner {
  final calls = <List<String>>[];
  final writes = <List<String>>[];
  String branch = 'main';
  String head = revisionHead;
  String records = '';
  String index = 'index';
  String diff = 'diff';
  String stat = ' file.txt | 1 +';
  String? marker;
  bool merge = false;
  bool sequencer = false;
  bool conflictOnWrite = false;
  void Function()? onStatus;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) async {
    calls.add(args);
    GitCommandResult result(String out, [int code = 0]) => GitCommandResult(
      exitCode: code,
      stdout: out,
      stderr: code == 0 ? '' : 'sensitive failure text',
    );
    final argv = args.skipWhile((a) => a == '--no-replace-objects').toList();
    switch (argv.first) {
      case 'rev-parse':
        if (argv.last == '--absolute-git-dir') return result('$dir/.git\n');
        if (argv.last == marker) return result('$revisionOther\n');
        return result('', 1);
      case 'hash-object':
        if (sequencer && argv.last.endsWith('sequencer/todo')) {
          return result(revisionHead);
        }
        return result('', 128);
      case 'ls-files':
        return result(index);
      case 'status':
        onStatus?.call();
        return result(
          '# branch.oid $head\x00# branch.head $branch\x00$records',
        );
      case 'for-each-ref':
        return result('$revisionHead\x00main\n$revisionOther\x00topic/other\n');
      case 'log':
        final id = argv[argv.length - 2];
        final subject = id == revisionOther ? 'Side change' : 'Current change';
        final parents = merge ? '$revisionBase $revisionHead' : revisionBase;
        return result('$id\x00$parents\x00Sam\x002026-04-01\x00$subject\x00');
      case 'cat-file':
        return result('tree $revisionHead\nparent $revisionBase\n\nmessage');
      case 'diff-tree':
      case 'diff':
        return result(argv.contains('--stat') ? stat : diff);
      case '-c':
        writes.add(argv);
        if (conflictOnWrite) {
          marker = 'CHERRY_PICK_HEAD';
          records =
              'u UU N... 100644 100644 100644 100644 '
              '$revisionBase $revisionHead $revisionOther conflict file.txt\x00';
          return result('', 1);
        }
        marker = null;
        records = '';
        return result('');
      default:
        throw StateError('Unexpected command ${argv.first}');
    }
  }
}
