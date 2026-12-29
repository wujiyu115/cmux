import 'package:teampilot/services/git/git_command_runner.dart';

const stashOid = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const otherOid = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

class StashFakeRunner implements GitCommandRunner {
  final writes = <List<String>>[];
  final calls = <List<String>>[];
  String branch = 'main';
  String head = otherOid;
  String gitDir = '/repo/.git';
  String tracked = '+one';
  String staged = '';
  String untrackedHash = stashOid;
  String ref = stashOid;
  bool conflict = false;
  bool failApply = false;
  bool failDrop = false;
  void Function()? onApply;
  int listReads = 0;
  String entries = '$stashOid\x00On main: draft\x00';

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) async {
    calls.add(args);
    GitCommandResult ok(String out) =>
        GitCommandResult(exitCode: 0, stdout: out, stderr: '');
    const failed = GitCommandResult(
      exitCode: 1,
      stdout: '',
      stderr: 'private-diagnostic',
    );
    switch (args.first) {
      case 'rev-parse':
        if (args.contains('--is-inside-work-tree')) return ok('true\n');
        if (args.contains('--show-prefix')) return ok('\n$gitDir\n');
        if (args.contains('--verify')) return ok('$ref\n');
      case 'status':
        return ok(
          '# branch.oid $head\x00# branch.head $branch\x00'
          '${conflict ? 'u UU N... 100644 100644 100644 100644 $head $head $head a\x00' : '1 .M N... 100644 100644 100644 $head $head a\x00'}'
          '? -file name\x00',
        );
      case 'diff':
        return ok(args.contains('--cached') ? staged : tracked);
      case 'hash-object':
        return ok('$untrackedHash\n');
      case 'stash':
        switch (args[1]) {
          case 'list':
            listReads++;
            return ok(entries);
          case 'show':
            return ok('diff --git a/a b/a\n-old\n+new\n');
          case 'push':
            writes.add(args);
            entries = '$otherOid\x00On main: save\x00$entries';
            return ok('');
          case 'apply':
            writes.add(args);
            onApply?.call();
            if (failApply) {
              conflict = true;
              return failed;
            }
            return ok('');
          case 'drop':
            writes.add(args);
            if (failDrop) return failed;
            entries = '';
            return ok('');
        }
    }
    throw StateError('Unexpected command ${args.first}');
  }
}
