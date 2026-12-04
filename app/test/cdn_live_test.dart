// Smoke test against the live CDN (network). Skipped by default; run it before a release with
//   flutter test --run-skipped --tags live test/cdn_live_test.dart
@Tags(['live'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:readle/content/cdn/content_client.dart';
import 'package:readle/content/cdn/content_store.dart';
import 'package:readle/content/cdn/fetcher.dart';
import 'package:readle/content/cdn/manifest.dart';
import 'package:readle/content/content_repository.dart';
import 'package:readle/content/layered_repository.dart';
import 'package:readle/content/linker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(await File(key).readAsBytes());
}

void main() {
  test('live manifest, feed and A1 stories verify, and Readle links their words', () async {
    final fetcher = HttpFetcher();
    final base = Uri.parse(cdnBase);
    final r = await fetcher.get(base.resolve('manifest.json'));
    expect(r.status, 200);
    expect(r.etag, isNotNull);
    final m = Manifest.fromJson(jsonDecode(utf8.decode(r.body)) as Map<String, dynamic>);
    expect(m.minClient, lessThanOrEqualTo(contentClientVersion), reason: 'this build can still read the CDN');
    expect(m.contentVersion, greaterThanOrEqualTo(bundledContentVersion));

    final feed = FeedStory.listFromJson(
      jsonDecode(utf8.decode(await fetchVerified(fetcher, base.resolve(m.feedStories!.url), m.feedStories!.sha256)))
          as Map<String, dynamic>,
    );
    expect(feed, isNotEmpty);

    final a1 = m.levels['A1']!.stories!;
    final pack = jsonDecode(utf8.decode(await fetchVerified(fetcher, base.resolve(a1.url), a1.sha256))) as Map<String, dynamic>;
    final linker = Linker.fromJson(jsonDecode(File('assets/linker/linker.json').readAsStringSync()) as Map<String, dynamic>);
    var words = 0, linked = 0;
    for (final s in (pack['stories'] as List).cast<Map<String, dynamic>>()) {
      for (final sentence in (s['sentences'] as List).cast<Map<String, dynamic>>()) {
        for (final t in linker.tokenise(sentence['de'] as String).whereType<List>()) {
          words++;
          if (t.length > 1) linked++;
        }
      }
    }
    expect(linked / words, greaterThan(0.95), reason: '$linked of $words words linked');

    // Every path the client would follow passes its checks: A1 story images and all word clips.
    final index = m.levels['A1']!.index!;
    final images =
        (jsonDecode(utf8.decode(await fetchVerified(fetcher, base.resolve(index.url), index.sha256)))
                as Map<String, dynamic>)['story_images']
            as Map<String, dynamic>;
    for (final img in images.values.cast<Map<String, dynamic>>()) {
      checkedPath(img['url'] as String);
      checkedSha256(img['sha256'] as String);
    }
    final lookup =
        jsonDecode(utf8.decode(await fetchVerified(fetcher, base.resolve(m.lookup!.url), m.lookup!.sha256))) as Map<String, dynamic>;
    final clips = (lookup['clips'] as Map<String, dynamic>).values.cast<Map<String, dynamic>>().toList();
    for (final c in clips) {
      checkedPath(c['url'] as String);
    }
    for (final s in (pack['stories'] as List).cast<Map<String, dynamic>>()) {
      checkedSlug((s['slug'] as String?) ?? (s['id'] as String).replaceFirst('de.story.', ''));
    }
    expect(clips.length, greaterThan(6000));
  });

  test('live C1: the client installs the 20 C1 stories with their words; they link, gloss and play their clips', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null; // the test binding answers every request with 400: use the network
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final root = Directory.systemTemp.createTempSync('readle-live-c1');
    addTearDown(() => root.deleteSync(recursive: true));
    final bundle = _DiskBundle();
    final bundled = AssetContentRepository(bundle: bundle, decodeInIsolate: false);
    final client = ContentClient(
      fetcher: HttpFetcher(),
      store: ContentStore(root),
      prefs: prefs,
      bundledIds: {for (final s in await bundled.library()) s.id},
    );
    await client.check();
    expect(client.kind, UpdateKind.available);
    expect(await client.update(), isTrue);
    final repo = LayeredContentRepository(bundled: bundled, store: ContentStore(root), bundle: bundle);
    await repo.reload();

    final c1 = (await repo.library()).where((s) => s.level == 'C1').toList();
    expect(c1, hasLength(20));
    final dict = await repo.dictionary();
    final c1Words = dict.values.where((e) => e.cefr == 'C1').toList();
    expect(c1Words.length, greaterThan(2000));
    // 18+ marks were narrowed to drug and violence words (content, 24 Nov): a few, never most.
    expect(dict.values.where((e) => e.adultsOnly).length, inInclusiveRange(1, 60));
    var words = 0, linked = 0, c1Linked = 0;
    for (final meta in c1) {
      final story = await repo.story(meta.id);
      for (final s in story.sentences) {
        for (final t in s.tokens.where((t) => t.isWord)) {
          words++;
          if (t.key != null) {
            linked++;
            expect(dict[t.key], isNotNull, reason: '${t.text} → ${t.key}');
            if (dict[t.key]!.cefr == 'C1') c1Linked++;
          }
        }
      }
    }
    expect(linked / words, greaterThan(0.9), reason: '$linked of $words C1-story words linked');
    expect(c1Linked, greaterThan(200), reason: 'C1 words come from the downloaded words file');
    // CDN v4 (25 Nov): every C1 word has an Otto clip; any without one falls back to the device voice.
    final voiced = c1Words.where((e) => repo.wordAudio(e)?.startsWith('https://') ?? false).length;
    expect(voiced, greaterThan(c1Words.length * 0.95), reason: '$voiced of ${c1Words.length} C1 words play a CDN clip');
    expect(c1.where((s) => s.image != null).length, greaterThanOrEqualTo(15), reason: 'story pictures; any without one is text-only');
    // ignore: avoid_print
    print(
      'live C1: ${c1.length} stories, ${c1Words.length} C1 words, $linked/$words linked ($c1Linked C1), '
      '${c1.where((s) => s.image != null).length} with a picture',
    );
  }, timeout: const Timeout(Duration(minutes: 3)));
}
