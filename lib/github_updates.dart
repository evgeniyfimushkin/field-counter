import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;

const releaseRepository = 'evgeniyfimushkin/field-counter';
const _maxBytes = 512 * 1024 * 1024;

/// Metadata only. For direct Android distribution from a public repository.
/// Tags must be vMAJOR.MINOR.PATCH. Increase versionCode for each APK.
/// Verify SHA-256 and the app's package/signing identity before installation.
typedef ApkRelease = ({
  String version,
  String notes,
  Uri url,
  int bytes,
  String sha256,
});

class GitHubUpdates {
  final String repository;
  GitHubUpdates(this.repository) {
    if (!RegExp(r'^[a-zA-Z0-9-]+/[a-zA-Z0-9_][a-zA-Z0-9_.-]*$')
        .hasMatch(repository)) {
      throw ArgumentError.value(
        repository,
        'repository',
        'Expected owner/repo',
      );
    }
  }

  /// Returns null for a stable version no newer than the installed version.
  /// Throws on an unavailable repository, bad metadata or missing APK.
  Future<ApkRelease?> check(String installed) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      return await _fetch(
        client,
        installed,
      ).timeout(const Duration(seconds: 15));
    } finally {
      client.close(force: true);
    }
  }

  Future<ApkRelease?> _fetch(HttpClient client, String installed) async {
    final request = await client.getUrl(
      Uri.https('api.github.com', '/repos/$repository/releases/latest'),
    );
    request.followRedirects = false;
    request.headers.set('User-Agent', 'Field-Counter');
    request.headers.set('Accept', 'application/vnd.github+json');
    final response = await request.close();
    if (response.statusCode == 404) {
      return null;
    }
    if (response.statusCode != 200) {
      throw HttpException('GitHub Releases HTTP ${response.statusCode}');
    }
    final bytes = <int>[];
    await for (final chunk in response) {
      if (bytes.length + chunk.length > 2097152) {
        throw const FormatException('Release response too large');
      }
      bytes.addAll(chunk);
    }
    return parse(
      installed,
      jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>,
    );
  }

  List<int> _parts(String version) {
    if (!RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+$').hasMatch(version)) {
      throw const FormatException('Expected MAJOR.MINOR.PATCH');
    }
    return version.split('.').map(int.parse).toList();
  }

  ApkRelease? parse(String installed, Map<String, dynamic> release) {
    if (release['draft'] != false || release['prerelease'] != false) {
      throw const FormatException('Expected stable release');
    }
    final tag = release['tag_name'] as String;
    if (!tag.startsWith('v')) throw const FormatException('Missing v prefix');
    final version = tag.substring(1);
    final latest = _parts(version),
        current = _parts(installed.split('+').first);
    for (var i = 0; i < 3; i++) {
      if (latest[i] > current[i]) break;
      if (latest[i] < current[i] || i == 2) return null;
    }
    const filename = 'field-counter.apk';
    final url = Uri.https(
      'github.com',
      '/$repository/releases/download/$tag/$filename',
    );
    final assets = (release['assets'] as List).whereType<Map>().where(
      (a) => a['name'] == filename,
    );
    if (assets.length != 1) {
      throw const FormatException('Expected one field-counter.apk');
    }
    final asset = assets.single;
    final digest = asset['digest'];
    if (asset['state'] != 'uploaded' ||
        asset['browser_download_url'] != url.toString() ||
        asset['size'] is! int ||
        asset['size'] <= 0 ||
        asset['size'] > _maxBytes ||
        digest is! String ||
        !RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest)) {
      throw const FormatException('Invalid APK metadata');
    }
    return (
      version: version,
      notes: release['body'] as String? ?? '',
      url: url,
      bytes: asset['size'] as int,
      sha256: digest.substring(7),
    );
  }
}

/// Only fetch from this app's public release and GitHub's HTTPS asset hosts.
Future<File> downloadApk(
  ApkRelease release,
  Directory cache,
  void Function(double) onProgress,
) async {
  final expected = Uri.https(
    'github.com',
    '/$releaseRepository/releases/download/v${release.version}/field-counter.apk',
  );
  if (release.url != expected ||
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(release.sha256) ||
      !RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+$').hasMatch(release.version) ||
      release.bytes <= 0 ||
      release.bytes > _maxBytes) {
    throw const FormatException('Unexpected APK source or size');
  }
  final directory = await Directory('${cache.path}/updates')
      .create(recursive: true);
  final target = File('${directory.path}/${release.sha256}.apk');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    if (await target.exists() &&
        (await target.length()) == release.bytes &&
        (await crypto.sha256.bind(target.openRead()).first).toString() ==
            release.sha256) {
      onProgress(1);
      return target;
    }
    var url = release.url;
    for (var attempt = 0; attempt < 5; attempt++) {
      if (url.scheme != 'https' ||
          url.port != 443 ||
          url.userInfo.isNotEmpty ||
          !{
            'github.com',
            'release-assets.githubusercontent.com',
            'objects.githubusercontent.com',
          }.contains(url.host)) {
        throw const FormatException('Unexpected redirect');
      }
      final request = await client.getUrl(url);
      request.followRedirects = false;
      request.headers.set('User-Agent', 'Field-Counter');
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if (response.isRedirect) {
        final location = response.headers.value('location');
        if (location == null) throw const FormatException('Missing asset URL');
        url = url.resolve(location);
        continue;
      }
      if (response.statusCode != 200) {
        throw HttpException('GitHub HTTP ${response.statusCode}');
      }
      final output = await target.open(mode: FileMode.write);
      var bytes = 0;
      try {
        await for (final part in response.timeout(
          const Duration(seconds: 30),
        )) {
          bytes += part.length;
          if (bytes > release.bytes) {
            throw const FormatException('Unexpected size');
          }
          await output.writeFrom(part);
          onProgress(bytes / release.bytes);
        }
      } finally {
        await output.close();
      }
      if (bytes != release.bytes ||
          (await crypto.sha256.bind(target.openRead()).first).toString() !=
              release.sha256) {
        throw const FormatException('APK checksum mismatch');
      }
      return target;
    }
    throw const HttpException('Too many redirects');
  } catch (_) {
    if (await target.exists()) await target.delete();
    rethrow;
  } finally {
    client.close(force: true);
  }
}
