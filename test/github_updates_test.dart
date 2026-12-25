import 'package:field_counter/github_updates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final client = GitHubUpdates('demo/project');
  final asset = <String, dynamic>{
    'name': 'field-counter.apk',
    'state': 'uploaded',
    'size': 20,
    'digest': 'sha256:${'a' * 64}',
    'browser_download_url': 'https://github.com/demo/project/releases/download/v1.10.0/field-counter.apk',
  };
  final data = <String, dynamic>{
    'tag_name': 'v1.10.0',
    'draft': false,
    'prerelease': false,
    'assets': [asset],
  };
  test('numeric versions and no downgrade', () {
    expect(client.parse('1.9.9+22', data)!.version, '1.10.0');
    expect(client.parse('1.10.0', data), isNull);
    expect(client.parse('2.0.0', data), isNull);
  });
  test('rejects invalid metadata and untrusted downloads', () {
    for (final invalid in [
      {'draft': true},
      {'prerelease': true},
      {'assets': []},
      {
        'assets': [
          {...asset, 'digest': null},
        ],
      },
      {
        'assets': [
          {...asset, 'browser_download_url': 'https://example.com/'},
        ],
      },
    ]) {
      expect(
        () => client.parse('1.0.0', {...data, ...invalid}),
        throwsFormatException,
      );
    }
  });
}
