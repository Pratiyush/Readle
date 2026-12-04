# Readle Deutsch

Learn German by reading short stories — a [Readle](https://play.google.com/store/apps/details?id=com.langster.languages)-style
reader built on the stories and dictionary from [Lernle](https://github.com/Pratiyush/lernle).

Two front ends over one compiled content set:

- **The Flutter app** (`app/`, Android + iOS): the store app. AdMob behind UMP consent and the iOS
  ATT prompt (built behind `ADS_ENABLED`), a daily reminder, sharing, and new content (C1) from the
  hub's content CDN behind `CONTENT_CDN_ENABLED`. "Readle" is a working title; the store name is still open.
- **The web app** (PWA): phones and desktops, offline once loaded, no account and no ads.

## Features

- **107 illustrated stories**, levels A1–B2, in three collections (fiction, culture, facts), plus
  **20 C1 stories** the app downloads from the content CDN (with their 2,305 words).
  Filter by level, collection or unread, or search.
- **Story of the day** — the same pick all day, preferring stories you haven't read.
- **Tap any word** for its meaning: article and plural for nouns, IPA, CEFR level, an example
  sentence, and a note when the word is an inflected form ("gibt is a form of geben") or a compound.
  Each word plays its recorded clip (the hub's one ElevenLabs voice, Otto): 1,334 of 1,345 entries;
  the device voice reads the rest.
  96% of the words in the stories link to a dictionary entry.
- **Sentence translations** — tap ⇄ after a sentence, or **EN** to show them all.
- **Listen** — the story is read aloud sentence by sentence with the current one highlighted,
  using the device's German voice. Single words can be played too.
- **Comprehension quiz** after every story: word meanings plus sentence translations.
- **My words** — save words while reading, then review them as flashcards with spaced repetition
  (Leitner boxes: 1, 3, 7, 14, 30, 60 days).
- **Progress** — day streak, daily goal, stories read per level, words saved and mastered.
- Adjustable text size, light/dark theme, speech speed.

## Run it

```sh
npm install
npm run dev        # http://localhost:5173
npm test           # unit + content integrity tests
npm run e2e        # Playwright end-to-end tests (phone + tablet) against the production build
npm run build      # static site in dist/
```

## Android + iOS

The store app is a Flutter port in [`app/`](app/README.md) that ships the same compiled content
(`app/assets/content` links to `public/content`). Its end-to-end flows run headless
(`flutter test`) and on devices (`flutter test integration_test -d <device>`); CI runs both on an
Android emulator and an iOS simulator (`.github/workflows/app.yml`).

CI (`.github/workflows/ci.yml`) typechecks, tests and builds every push and pull request. Deploying
to GitHub Pages is opt-in: enable Pages with source "GitHub Actions" and set the repository variable
`DEPLOY_PAGES=true`; pushes to the default branch then deploy.

## Content

Everything the app reads lives in `public/content/` and is compiled from a Lernle checkout:

```sh
git clone https://github.com/Pratiyush/lernle ../lernle
npm run content    # python3 tools/build_content.py ../lernle
```

The build script tokenises every sentence and links each word to a dictionary entry ahead of time,
so tapping a word is a lookup with no runtime lemmatiser. Lookups go through the exact headword,
noun plurals, verb conjugation tables, Lernle's frequency form→lemma aliases, inflection endings and,
for compounds, the head noun. `tools/supplement.jsonl` adds frequent story words Lernle's deck lacks.

Sources used: `content/stories/de` (stories + illustrations), `content/lemmas/de.jsonl`,
`content/gap/{reauthored,reenrich,authored,curated,examples}_*`, `content/grammar/conjugation.jsonl`,
`content/freq/de_form_alias.tsv.gz` (derived from MIT-licensed FrequencyWords). Lernle's harvested
material (`harvest/`, `lemmas/de_tobo.jsonl`) is deliberately **not** used.

The story text comes from the hub's shared content repo when it has the story
(`../content/stories/<level>/`): the 107 stories were AI-reviewed on 24 Nov (Opus + Codex, 92
sentences fixed). Word clips missing from Lernle's deck come from `../content/media/audio` (same
voice; a noun's clip must say the entry's article). A native speaker has not checked a sample yet.
