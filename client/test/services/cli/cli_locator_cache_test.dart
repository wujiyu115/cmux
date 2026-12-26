import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/cli/cli_locator_cache.dart';
import 'package:teampilot/services/cli/cli_tool_locator.dart';

void main() {
  group('CliLocatorCache', () {
    test('caches success until ttl expires', () async {
      var now = DateTime(2025, 1, 1);
      final cache = CliLocatorCache(
        successTtl: const Duration(minutes: 5),
        clock: () => now,
      );
      var calls = 0;
      Future<String?> lookup() async {
        calls++;
        return '/usr/bin/tool';
      }

      expect(await cache.resolve('k', lookup), '/usr/bin/tool');
      expect(await cache.resolve('k', lookup), '/usr/bin/tool');
      expect(calls, 1);

      now = now.add(const Duration(minutes: 6));
      expect(await cache.resolve('k', lookup), '/usr/bin/tool');
      expect(calls, 2);
    });

    test('caches failures only briefly', () async {
      var now = DateTime(2025, 1, 1);
      final cache = CliLocatorCache(
        failureTtl: const Duration(seconds: 10),
        clock: () => now,
      );
      var calls = 0;
      Future<String?> lookup() async {
        calls++;
        return null;
      }

      expect(await cache.resolve('k', lookup), isNull);
      expect(await cache.resolve('k', lookup), isNull);
      expect(calls, 1);

      now = now.add(const Duration(seconds: 11));
      expect(await cache.resolve('k', lookup), isNull);
      expect(calls, 2);
    });

    test('deduplicates concurrent lookups', () async {
      final cache = CliLocatorCache();
      var calls = 0;
      Future<String?> lookup() async {
        calls++;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return '/opt/bin/tool';
      }

      final results = await Future.wait([
        cache.resolve('k', lookup),
        cache.resolve('k', lookup),
        cache.resolve('k', lookup),
      ]);
      expect(results, everyElement('/opt/bin/tool'));
      expect(calls, 1);
    });

    test('isolates distinct keys (path or target change)', () async {
      final cache = CliLocatorCache();
      final calls = <String, int>{};
      Future<String?> lookupFor(String key) async {
        calls[key] = (calls[key] ?? 0) + 1;
        return key == 'path=a' ? '/a/tool' : '/b/tool';
      }

      expect(
        await cache.resolve('path=a', () => lookupFor('path=a')),
        '/a/tool',
      );
      expect(
        await cache.resolve('path=b', () => lookupFor('path=b')),
        '/b/tool',
      );
      expect(
        await cache.resolve('path=a', () => lookupFor('path=a')),
        '/a/tool',
      );
      expect(calls['path=a'], 1);
      expect(calls['path=b'], 1);
    });

    test('drops cached hit when target disappears', () async {
      final cache = CliLocatorCache();
      var calls = 0;
      var exists = true;
      Future<String?> lookup() async {
        calls++;
        return '/usr/bin/tool';
      }

      await cache.resolve('k', lookup, isValid: (_) => exists);
      await cache.resolve('k', lookup, isValid: (_) => exists);
      expect(calls, 1);

      exists = false;
      await cache.resolve('k', lookup, isValid: (_) => exists);
      expect(calls, 2);
    });

    test(
      'treats thrown lookups as failures and clears in-flight state',
      () async {
        final cache = CliLocatorCache(failureTtl: Duration.zero);
        var calls = 0;
        Future<String?> failing() async {
          calls++;
          throw ProcessException('which', const []);
        }

        expect(await cache.resolve('k', failing), isNull);
        expect(await cache.resolve('k', failing), isNull);
        expect(calls, 2);
      },
    );
  });

  group('CliToolLocator caching', () {
    setUp(CliToolLocator.debugResetLocatorCache);

    test('caches repeated default-runner style lookups', () async {
      final dir = await Directory.systemTemp.createTemp('cli-locator-cache');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}${Platform.pathSeparator}tool')
        ..writeAsStringSync('#!/bin/sh\n');
      var now = DateTime(2025, 1, 1);
      final cache = CliLocatorCache(clock: () => now);
      var calls = 0;
      Future<ProcessResult> runner(
        String executable,
        List<String> arguments, {
        Encoding? stdoutEncoding,
        Encoding? stderrEncoding,
      }) async {
        calls++;
        return ProcessResult(1, 0, '${file.path}\n', '');
      }

      final locator = const CliToolLocator('tool');
      final first = await locator.locate(
        runner: runner,
        isWindowsOverride: false,
        cache: cache,
      );
      final second = await locator.locate(
        runner: runner,
        isWindowsOverride: false,
        cache: cache,
      );
      expect(first, file.path);
      expect(second, first);
      expect(calls, 1);

      now = now.add(const Duration(minutes: 10));
      await locator.locate(
        runner: runner,
        isWindowsOverride: false,
        cache: cache,
      );
      expect(calls, 2);
    });

    test('does not cache injected runners without an explicit cache', () async {
      var calls = 0;
      Future<ProcessResult> runner(
        String executable,
        List<String> arguments, {
        Encoding? stdoutEncoding,
        Encoding? stderrEncoding,
      }) async {
        calls++;
        return ProcessResult(1, 0, '/usr/local/bin/tool\n', '');
      }

      final locator = const CliToolLocator('tool');
      await locator.locate(runner: runner, isWindowsOverride: false);
      await locator.locate(runner: runner, isWindowsOverride: false);
      expect(calls, 2);
    });

    test('preserves windows native executable preference', () async {
      Future<ProcessResult> runner(
        String executable,
        List<String> arguments, {
        Encoding? stdoutEncoding,
        Encoding? stderrEncoding,
      }) async {
        return ProcessResult(
          1,
          0,
          'C:\\npm\\tool\r\nC:\\npm\\tool.cmd\r\n',
          '',
        );
      }

      final located = await CliToolLocator('tool').locate(
        runner: runner,
        isWindowsOverride: true,
        includeShellFallback: false,
        cache: CliLocatorCache(),
      );
      expect(located, 'C:\\npm\\tool.cmd');
    });

    test('invalidates cached lookup when the located file is gone', () async {
      final dir = await Directory.systemTemp.createTemp('cli-locator-test');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}${Platform.pathSeparator}tool')
        ..writeAsStringSync('#!/bin/sh\n');
      var calls = 0;
      Future<ProcessResult> runner(
        String executable,
        List<String> arguments, {
        Encoding? stdoutEncoding,
        Encoding? stderrEncoding,
      }) async {
        calls++;
        return ProcessResult(1, 0, '${file.path}\n', '');
      }

      final cache = CliLocatorCache();
      final locator = const CliToolLocator('tool');
      expect(
        await locator.locate(
          runner: runner,
          isWindowsOverride: false,
          cache: cache,
        ),
        file.path,
      );
      file.deleteSync();
      expect(
        await locator.locate(
          runner: runner,
          isWindowsOverride: false,
          cache: cache,
        ),
        file.path,
      );
      expect(calls, 2);
    });
  });
}
