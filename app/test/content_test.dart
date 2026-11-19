import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:readle/content/content_repository.dart';
import 'package:readle/content/models.dart';
import 'package:readle/logic/quiz.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final repo = AssetContentRepository(bundle: rootBundle, decodeInIsolate: false);
  late List<StoryMeta> library;
  late Dictionary dict;
  late List<Story> stories;

  setUpAll(() async {
    library = await repo.library();
    dict = await repo.dictionary();
    stories = await Future.wait(library.map((m) => repo.story(m.id)));
  });

  test('has stories at every bundled level (C1 comes from the CDN)', () {
    expect(library.length, greaterThan(50));
    expect(library.where((s) => s.level == 'C1'), isEmpty);
    for (final l in bundledLevels) {
      expect(library.any((s) => s.level == l), isTrue, reason: l);
    }
  });

  test('tokens reassemble each sentence and link only to real entries', () {
    for (final story in stories) {
      for (final s in story.sentences) {
        expect(s.tokens.map((t) => t.text).join(), s.de, reason: story.id);
        for (final t in s.tokens.where((t) => t.key != null)) {
          expect(dict.containsKey(t.key), isTrue, reason: '${story.id}: ${t.key}');
        }
      }
    }
  });

  test('every story yields a solvable quiz with same-part-of-speech distractors', () {
    final posOf = <String, Set<String>>{};
    for (final e in dict.values) {
      (posOf[e.gloss] ??= {}).add(e.pos);
    }
    for (final story in stories) {
      final qs = buildQuiz(story, dict);
      expect(qs.length, greaterThanOrEqualTo(3), reason: story.id);
      for (final q in qs) {
        expect(q.answer, inInclusiveRange(0, q.options.length - 1));
        expect(q.options.toSet().length, q.options.length, reason: story.id);
        if (q.kind == QuestionKind.word) {
          final shared = q.options.map((o) => posOf[o]!).reduce((a, b) => a.intersection(b));
          expect(shared, isNotEmpty, reason: '${story.id}: ${q.prompt} → ${q.options}');
        }
      }
    }
  });

  test('every recorded pronunciation the dictionary names is a bundled asset', () async {
    final withAudio = dict.values.where((e) => e.audio != null).toList();
    expect(withAudio.length / dict.length, greaterThan(0.85));
    for (final e in withAudio) {
      final path = repo.wordAudio(e)!;
      expect((await rootBundle.load(path)).lengthInBytes, greaterThan(1000), reason: path);
    }
  });

  test('list cards get a small thumbnail, not the 1536 px hero', () async {
    final pictured = library.where((s) => s.image != null).toList();
    expect(pictured.where((s) => s.thumb == null), isEmpty);
    var heroes = 0, thumbs = 0;
    for (final s in pictured) {
      heroes += (await rootBundle.load('assets/content/${s.image}')).lengthInBytes;
      thumbs += (await rootBundle.load('assets/content/${s.thumb}')).lengthInBytes;
    }
    expect(thumbs, lessThan(heroes / 4), reason: 'thumbs $thumbs bytes vs heroes $heroes');
  });

  test('adults-only words (min_age 18) are never asked, nor offered as a wrong answer', () {
    final story = stories.first;
    final asked = buildQuiz(story, dict, seed: 'x').where((q) => q.kind == QuestionKind.word).toList();
    expect(asked, isNotEmpty);
    final adult = {
      for (final e in dict.entries)
        e.key: e.value.display == asked.first.prompt
            ? DictEntry(
                headword: e.value.headword,
                pos: e.value.pos,
                en: e.value.en,
                gender: e.value.gender,
                cefr: e.value.cefr,
                minAge: 18,
              )
            : e.value,
    };
    final again = buildQuiz(story, adult, seed: 'x');
    expect(again.map((q) => q.prompt), isNot(contains(asked.first.prompt)));
    final gloss = dict.values.firstWhere((e) => e.display == asked.first.prompt).gloss;
    expect(again.expand((q) => q.options), isNot(contains(gloss)));
  });

  test('a seed reproduces the same quiz', () {
    final a = buildQuiz(stories.first, dict, seed: 'x');
    final b = buildQuiz(stories.first, dict, seed: 'x');
    expect(a.map((q) => q.options), b.map((q) => q.options));
  });

  test('names are not linked through a compound tail', () async {
    final brot = await repo.story('brot');
    final deutschland = brot.sentences.first.tokens.firstWhere((t) => t.text == 'Deutschland');
    expect(deutschland.key, isNull);
  });
}
