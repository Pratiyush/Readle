// A miniature german-content CDN (manifest@1 layout, content-addressed files) with one story the
// app doesn't bundle. Served from memory for unit and UI tests, or written to disk for
// `content/tools/serve` in the end-to-end test.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:readle/content/cdn/fetcher.dart';

const newSlug = 'neuer-baecker';
const newTitle = 'Der neue Bäcker';
const c1Slug = 'der-abdruck';

class CdnFixture {
  /// [c1] adds a C1 level like the live CDN's: a story without a picture, a words file (one word
  /// for adults only), and audio / icon packs Readle must not download.
  /// [fresh] false: the feed lists only stories the app bundles (nothing new for Readle).
  CdnFixture({int version = 2, int minClient = 1, List<int>? image, String slug = newSlug, bool c1 = false, bool fresh = true}) {
    final img = image ?? File('assets/content/images/brot.webp').readAsBytesSync();
    final story = {
      'id': 'de.story.$slug',
      'slug': slug,
      'title': newTitle,
      'cefr': 'A1',
      'published_at': '2099-01-01',
      'collection': 'fiction',
      'sentences': [
        {'de': 'Der Bäcker gibt mir ein Brot.', 'en': 'The baker gives me a loaf of bread.'},
        {'de': 'Die Abbuchung kommt morgen.', 'en': 'The debit comes tomorrow.'},
      ],
      'image': {'path': 'story-images/de.story.$slug.webp'},
      'audio': null,
    };
    final brot = {...story, 'id': 'de.story.brot', 'slug': 'brot', 'title': 'Brot ist hier wichtig'};
    final imageUrl = _file(img, 'webp');
    final pack = _hashed('stories/a1', {
      'schema': 'german-content/stories@1',
      'level': 'A1',
      'stories': [brot, story],
    });
    final index = _hashed('index/a1', {
      'schema': 'german-content/file-index@1',
      'level': 'A1',
      'story_images': {
        'de.story.$slug': {'path': 'story-images/x.webp', 'sha256': sha(img), 'bytes': img.length, 'url': imageUrl},
      },
    });
    final clip = _file(utf8.encode('ID3 fake clip'), 'mp3');
    final lookup = _hashed('lookup', {
      'schema': 'german-content/lookup@1',
      'clips': {
        'de.abbuchung.n': {'url': clip, 'sha256': sha(files[clip]!)},
        // C1 clips arrived with CDN v4 (25 Nov); Schnaps has none in the fixture: device voice.
        if (c1) 'de.abdruck.n': {'url': clip, 'sha256': sha(files[clip]!)},
      },
    });
    final c1Level = c1 ? _c1Level() : null;
    final feed = _hashed('feed/stories', {
      'schema': 'german-content/feed-stories@1',
      'stories': [
        {'id': 'de.story.brot', 'cefr': 'A1', 'level_file': pack.url},
        if (fresh) {'id': 'de.story.$slug', 'cefr': 'A1', 'level_file': pack.url},
        if (c1Level != null) {'id': 'de.story.$c1Slug', 'cefr': 'C1', 'level_file': c1Level['stories']['url']},
      ],
    });
    manifest = {
      'schema': 'german-content/manifest@1',
      'content_version': version,
      'content_hash': sha(utf8.encode('content $version ${c1 ? 'c1' : ''}')),
      'min_client': minClient,
      'levels': {
        'a1': {'stories': pack.json, 'index': index.json},
        'c1': ?c1Level,
      },
      'feed': {'stories': feed.json},
      'lookup': lookup.json,
    };
    files['manifest.json'] = utf8.encode(jsonEncode(manifest));
  }

  Map<String, dynamic> _c1Level() {
    final story = {
      'id': 'de.story.$c1Slug',
      'slug': c1Slug,
      'title': 'Spuren am Glas',
      'cefr': 'C1',
      'published_at': '2099-02-01',
      'collection': 'fiction',
      'sentences': [
        {'de': 'Die Polizei fand einen Abdruck am Glas.', 'en': 'The police found a print on the glass.'},
        {'de': 'Zwei Abdrücke führen zur Tür.', 'en': 'Two prints lead to the door.'},
        {'de': 'Auf dem Tisch steht ein Schnaps.', 'en': 'There is a schnapps on the table.'},
      ],
      'audio': null,
    };
    Map<String, dynamic> word(String id, String lemma, String article, String plural, String en, {int? minAge}) => {
      'id': id,
      'lemma': lemma,
      'article': article,
      'plural': plural,
      'pos': 'noun',
      'cefr': 'C1',
      'freq_rank': 9000,
      'ipa': null,
      'translations': {
        'en': [en],
      },
      'examples': [
        {'de': 'Die Polizei fand einen $lemma.', 'en': 'The police found a $en.'},
      ],
      'audio': null,
      'icon': null,
      'min_age': ?minAge,
    };
    final words = _hashed('words/c1', {
      'schema': 'german-content/words@1',
      'level': 'C1',
      'words': [
        word('de.abdruck.n', 'Abdruck', 'der', 'Abdrücke', 'imprint'),
        word('de.schnaps.n', 'Schnaps', 'der', 'Schnäpse', 'schnapps', minAge: 18),
      ],
    });
    final stories = _hashed('stories/c1', {
      'schema': 'german-content/stories@1',
      'level': 'C1',
      'stories': [story],
    });
    final index = _hashed('index/c1', {'schema': 'german-content/file-index@1', 'level': 'C1', 'story_images': {}});
    final audio = _hashed('packs/c1-audio-1', {'empty': true});
    final icons = _hashed('packs/c1-icons-1', {'icons': true});
    return {
      'words': words.json,
      'stories': stories.json,
      'index': index.json,
      'audio': [
        {...audio.json, 'count': 0},
      ],
      'icons': [icons.json],
    };
  }

  late final Map<String, dynamic> manifest;
  final files = <String, List<int>>{};
  final requests = <String>[];
  String etag = '"v1"';

  static String sha(List<int> b) => sha256.convert(b).toString();

  String _file(List<int> bytes, String ext) {
    final h = sha(bytes);
    final url = 'files/${h.substring(0, 2)}/$h.$ext';
    files[url] = bytes;
    return url;
  }

  ({String url, Map<String, dynamic> json}) _hashed(String stem, Object body) {
    final bytes = utf8.encode(jsonEncode(body));
    final h = sha(bytes);
    final url = '$stem.${h.substring(0, 12)}.json';
    files[url] = bytes;
    return (url: url, json: {'url': url, 'sha256': h, 'bytes': bytes.length});
  }

  /// Serves [files] from memory like the CDN, incl. If-None-Match on the manifest.
  Fetcher get fetcher => _MemoryFetcher(this);

  /// Writes the fixture as a dist/ directory for content/tools/serve.
  Directory writeTo(Directory dir) {
    for (final e in files.entries) {
      File('${dir.path}/${e.key}')
        ..createSync(recursive: true)
        ..writeAsBytesSync(e.value);
    }
    return dir;
  }
}

class _MemoryFetcher implements Fetcher {
  _MemoryFetcher(this.cdn);
  final CdnFixture cdn;
  bool offline = false;

  @override
  Future<FetchResult> get(Uri url, {String? etag}) async {
    final path = url.path.replaceFirst('/', '');
    cdn.requests.add(path);
    final body = cdn.files[path];
    if (body == null) return const FetchResult(404, []);
    if (path == 'manifest.json' && etag == cdn.etag) return FetchResult(304, const [], etag: cdn.etag);
    return FetchResult(200, body, etag: path == 'manifest.json' ? cdn.etag : null);
  }
}
