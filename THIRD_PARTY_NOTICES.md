# Third-party notices

NepType's [MIT license](LICENSE) covers project-authored code, documentation,
artwork, and the authored vocabulary in `data/sources/nepali-authored-v1.json`.
Third-party material and data derived from it retain their own terms. MIT does
not replace those terms or grant rights that the upstream contributors do not own.

These notices also apply to copies of the resources in platform folders,
generated source files, and packaged apps. Preserve the relevant notices when
redistributing source or binaries. Include `LICENSE`, this file, and the applicable
source notices with a distribution; retain the full CMU license text.

## CMU Pronouncing Dictionary

Copyright (C) 1993–2015 Carnegie Mellon University. All rights reserved.

The pinned source is `data/sources/cmudict.dict`. Its English word forms are
embedded in `GeneratedIndexes.swift` files by `scripts/build-indexes.py` and
copied into the portable and platform cores. The project code around those
words is MIT-licensed; the CMU-derived data retains the
[CMU redistribution conditions and disclaimer](data/sources/CMUDICT-LICENSE.txt).
That notice must accompany source and binary redistributions.

## Google Nepali pronunciation lexicon

Copyright 2018 Google Inc. Licensed under
[Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/).

The pinned source is `data/sources/google-ne-lexicon.tsv`, from
[Google language-resources, revision a90601024f07ab7e96c911243324e0adeb16da96](https://github.com/google/language-resources/blob/a90601024f07ab7e96c911243324e0adeb16da96/ne/data/lexicon.tsv).
`data/compiled/google-ne-aliases.tsv` and its platform copies are adaptations:
NepType selects Devanagari spelling and phonemic transcription rows, generates
approximate Roman aliases using project-authored rules with bounded variants,
and sorts and groups the resulting pairs.

Retain the [attribution and modification notice](data/sources/GOOGLE-NE-ATTRIBUTION.txt)
and the license link. Google does not endorse this adaptation.

## Google Books Ngram word counts (English suggestions)

Google Books Ngram Viewer data, version 3 (2020), licensed under
[Creative Commons Attribution 3.0 Unported](https://creativecommons.org/licenses/by/3.0/),
as published by
[gwordlist, revision 5e9902468ab09802474884c3df00d77463e5cb24](https://github.com/hackerb9/gwordlist/blob/5e9902468ab09802474884c3df00d77463e5cb24/frequency-alpha-alldicts.txt)
under the same license.

`engine/data/english-suggestions.tsv` is an adaptation, built by
`scripts/build-english-suggestions.py`: NepType keeps only the counts of words
in its own English lists, turns each into a rounded score and sets scores by
hand for chat words, contractions and words the books do not count. The words
themselves come from SCOWL (`data/sources/SCOWL-COPYRIGHT.txt`) and NepType's
own lists.

Retain the [attribution and modification notice](data/sources/GWORDLIST-ATTRIBUTION.txt)
and the license link. Neither Google nor gwordlist endorses NepType.

## Aksharantar Nepali training data

Source: AI4Bharat Aksharantar (Madhani et al.), revision
`e418c1fc928d9f5393af33268472cf20c1891be8`.
See the [pinned dataset card](https://huggingface.co/datasets/ai4bharat/Aksharantar/blob/e418c1fc928d9f5393af33268472cf20c1891be8/README.md)
and [paper](https://arxiv.org/abs/2205.03018).

`data/compiled/aksharantar-indiccorp-v1.tsv` and its platform copies contain
filtered, sorted, deduplicated IndicCorp-labeled training pairs. Scores were
discarded; ordering is not a frequency estimate. Exact transformations, counts,
and hashes are recorded in the
[manifest](data/compiled/aksharantar-indiccorp-v1.manifest.json).

This resource is **not covered by NepType's MIT license**. The existing project
audit records that upstream's CC0 statement applies to packaging of mined data,
while underlying text ownership and the exact source chain remain unresolved.
Making NepType open source or charging no fee does not resolve that question.
Redistribution rights, including commercial redistribution, still need to be
clarified before treating this index as freely redistributable.

Retain the [source notice](data/sources/AKSHARANTAR-ATTRIBUTION.txt).
See the [rights audit](evaluation/phase1/REPORT.md#aksharantar-archive-and-source-rights)
for the evidence and limits of that assessment. The current local builds include
this index; the repository's MIT license does not represent clearance for it.

## Nepali Wikipedia word counts

Text by Nepali Wikipedia contributors, from the
[2026-12-01 dump](https://dumps.wikimedia.org/newiki/20261201/) of
[ne.wikipedia.org](https://ne.wikipedia.org), licensed under
[Creative Commons Attribution-ShareAlike 4.0 International](https://creativecommons.org/licenses/by-sa/4.0/).

Two files are adaptations and are distributed under the same CC BY-SA 4.0 licence,
not NepType's MIT license. Both hold single words and counts, with no sentences:

- `engine/data/trusted-words.tsv`, built by `scripts/build-trusted-wordlist.py`;
- `engine/data/nepali-swipe.tsv`, built by `scripts/build-nepali-swipe.py`, which
  adds Roman spellings and words from NepType's own lists.

Retain the [attribution and modification notice](data/sources/WIKIPEDIA-NE-ATTRIBUTION.txt)
and the license link. The Wikimedia Foundation does not endorse NepType.

## Unicode CLDR (emoji suggestion words)

Copyright © 2015-2024 Unicode, Inc. Licensed under the
[Unicode License v3](https://www.unicode.org/license.txt) (SPDX `Unicode-3.0`).

The country and animal names in `engine/data/emoji-words.tsv` are adapted from
English and Nepali emoji and territory names in
[CLDR 49](https://github.com/unicode-org/cldr-json/tree/49.0.0) by
`scripts/build-emoji-words.py`. Keep the
[attribution, list of changes and license text](data/sources/CLDR-ATTRIBUTION.txt)
with source and binary redistributions.

## sambat (Bikram Sambat calendar table)

Copyright 2026 Rojan Acharya and the sambat contributors. Licensed under the
[Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0).

`engine/data/bikram-sambat.csv` is the month-length table `data/calendar.csv` of
[sambat, revision 32014630fb0fd63937736f4fe3b9d81d519b0d17](https://github.com/rjach/sambat/blob/32014630fb0fd63937736f4fe3b9d81d519b0d17/data/calendar.csv),
with only the years 2070 to 2083 and without its evidence columns. The shared engine
uses it for the Nepali dates of shortcuts. No code of sambat is included. Its NOTICE file
is in the [attribution notice](data/sources/SAMBAT-ATTRIBUTION.txt), which goes with every
copy of the engine; the license text is in `engine/data/RUST-LICENSES.txt`.

## Sparkle (Mac app updates)

The Mac app embeds [Sparkle](https://sparkle-project.org) 2.x
(`NepType.app/Contents/Frameworks/Sparkle.framework`) to install updates from
inside the app. Sparkle is distributed under the MIT license, with portions
under other permissive licenses listed in its license file. The full text is
copied into the app at `Contents/Resources/Licenses/SPARKLE-LICENSE.txt`.

## WinSparkle (Windows app updates)

The Windows pad installs `WinSparkle.dll` from
[WinSparkle](https://github.com/vslavik/winsparkle) 0.9.4 to install updates
from inside the app. `platforms/windows/installer/fetch-winsparkle.ps1` pins the
release by SHA-256. WinSparkle is distributed under the MIT license:

```text
Copyright (c) 2009-2026 Vaclav Slavik

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies
of the Software, and to permit persons to whom the Software is furnished to do
so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

WinSparkle's own license file also carries the OpenSSL Project acknowledgement:
"This product includes software developed by the OpenSSL Project for use in the
OpenSSL Toolkit (http://www.openssl.org/)."

## Google Play In-App Review (Android rating card)

The Android app includes `com.google.android.play:review` 2.0.2 and the Google
Play services and AndroidX libraries it depends on, to show Google Play's rating
card. Gradle downloads them from Google's Maven repository; they are not in this
repository. The review library is distributed under the
[Play Core Software Development Kit Terms of Service](https://developer.android.com/guide/playcore/license),
which allow it to be distributed only inside an app and not modified. It is not
covered by NepType's MIT license.

## Google Play In-App Updates (Android update banner)

The Android app includes `com.google.android.play:app-update` 2.1.0, to ask Google
Play for a newer version and install it. It comes from Google's Maven repository,
is not in this repository, and is distributed under the same
[Play Core Software Development Kit Terms of Service](https://developer.android.com/guide/playcore/license)
as the rating card above. It is not covered by NepType's MIT license.

## Cactus (speech runtime for voice typing)

The voice library in `voice/` runs its speech model with prebuilt binaries of
[Cactus](https://huggingface.co/Cactus-Compute/cactus) 4.2.2 by Cactus Compute,
revision `d5ad8824d2f5305114f9b2eceb1e7c682b4edfc1`, distributed under the
[Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0) and used
unmodified. They are not in this repository: `scripts/fetch-voice-runtime.py`
downloads them, pinned by SHA-256 in `voice/vendor/manifest.json`, with the
release's license file. No released NepType app includes them yet. An app that does
must ship that file, staged as `RUNTIME-LICENSE`.

These binaries, and the voice library built around them, contain compiled parts of
the LLVM C++ runtime (libc++, libc++abi and libunwind). It is distributed under the
[Apache License 2.0 with LLVM Exceptions](https://llvm.org/LICENSE.txt), which
allow such compiled parts to be redistributed without its notices.

The Windows runtime, `libcactus.dll`, also contains compiled parts of the
[MinGW-w64](https://www.mingw-w64.org/) runtime. Some of them are under licenses that
require their copyright and license notices to go with a binary. The project's own
collection of those notices is kept unmodified in
`platforms/windows/installer/licenses/MINGW-W64-RUNTIME.txt`. A Windows installer with
voice typing must ship that file, and places it in `licenses\voice\`.

## Shruti Nepali (speech model for voice typing)

[Shruti Nepali](https://huggingface.co/udgamlabs/shruti-nepali) by Udgam Labs,
revision `4866313819c08dc58cceacde4696649c9a12c8b8`, is distributed under the
[Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0) and used
unmodified. Like Cactus it is downloaded by hash, is not in this repository, and is
not in a released app yet. An app that includes it must ship its license and notice,
staged as `MODEL-LICENSE` and `MODEL-NOTICE`. Its notice:

```text
Shruti Nepali
Copyright 2026 Udgam Labs

This product is a modified version of Shruti Hindi (https://huggingface.co/udgamlabs/Shruti, Udgam Labs, Apache-2.0),
which is itself a modified version of Cactus Whistle (https://huggingface.co/Cactus-Compute/whistle), copyright Cactus
Compute, licensed under the Apache License, Version 2.0.

Changes made by Udgam Labs: added 400 Nepali vocabulary pieces to Shruti Hindi's vocabulary and used its Hindi
language tag for Nepali; retrained all model weights on Nepali and English speech with quantisation-aware training;
exported as shruti-nepali.cact.

The model runs in the Cactus needle engine (https://huggingface.co/Cactus-Compute/needle3), Apache-2.0, which is not
included in this repository.

Training data (credit appreciated). The Apache-2.0 licence of this model does not set or change the terms of any dataset:
- AI4Bharat IndicVoices, Nepali (CC-BY-4.0)
- ARTPARK-IISc Vaani, Nepali (transcribed part) (CC-BY-4.0)
- English reused from Shruti Hindi's training data: LibriSpeech (CC-BY-4.0), Mozilla Common Voice 17 English (CC0-1.0),
  AI4Bharat NPTEL (CC-BY-4.0)
Shruti Hindi's own training data (Hindi and English) is listed in its NOTICE.
```

## FLEURS (test recordings for voice typing)

[FLEURS](https://huggingface.co/datasets/google/fleurs) by Google (Conneau et al.,
[2022](https://arxiv.org/abs/2205.12446)), revision
`70bb2e84b976b7e960aa89f1c648e09c59f894dd`, licensed under
[Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/).

`evaluation/voice/manifest.json` holds the unmodified reference texts of 40 clips
from the Nepali test split. The recordings are downloaded for the accuracy check
only and are never in an app. Google does not endorse NepType.

## OpenSpec (development skills)

The `openspec-*` skills in `.claude/skills/` and the starter configuration in
`openspec/config.yaml` were generated by
[OpenSpec](https://github.com/Fission-AI/OpenSpec) 1.15.0, copyright (c) 2024
OpenSpec Contributors, under the MIT License. The full license text is in
[`.claude/skills/OPENSPEC_LICENSE.txt`](.claude/skills/OPENSPEC_LICENSE.txt).
They are development tools and are not included in the NepType apps or website.

## iPhone and Android Traditional keyboard layout

The Traditional key positions in `platforms/ios/NepTypeKeyboard/NepaliKeyLayout.swift`
and `platforms/android/app/src/main/java/app/neptype/keyboard/ime/NepaliKeyLayout.kt` adapt the MIT-licensed [Nepali MPP Traditional](https://keyman.com/en/keyboards/nepali_mpp_traditional)
phone layout as the documented basis. The Traditional mode uses the Gboard
Nepali (Nepal) visible key positions documented in the upstream review of
[PR #183](https://github.com/anuphunt/nep-type/pull/183#issuecomment-7815826842).
No Gboard software or assets are included.

[MIT license for the layout](platforms/ios/NepTypeKeyboard/NepaliLayouts-LICENSE.txt).

## Simple Icons (Linux Tux glyph)

The Linux platform icon on the public website is the Linux/Tux glyph from
[Simple Icons](https://simpleicons.org/icons/linux), package version 16.42.0
(<https://github.com/simple-icons/simple-icons/blob/16.42.0/icons/linux.svg>).
Simple Icons is released under [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/);
the glyph is drawn with `currentColor` so it follows each theme's Linux brand token.

The glyph is based on Tux, the Linux mascot, drawn by Larry Ewing with The GIMP.
Larry Ewing permits use and modification of the image provided that they and
The GIMP are acknowledged if someone asks. Simple Icons' CC0 release covers its
own files and does not replace those terms.

## Nepali Theme Toggle (website theme package)

The public website uses the published
[nepali-theme-toggle](https://www.npmjs.com/package/nepali-theme-toggle) package
(version 1.2.0) directly for the Light/System/Dark theme control, the no-flash head
script, the local theme preference and the fade page transition. The package
is from [nepali-theme-toggle](https://github.com/sanamhub/nepali-theme-toggle) by
Sanam Pakuwal, <https://nepali-theme-toggle.sanam.me>.

The sun, moon and System glyph geometry, flag toggle colours, track/knob sizing,
sliding and sun/moon animation behaviour, and light/dark toggle interaction in the
NepType apps are adapted natively from the same project. No web or Flutter package is
bundled in the native apps.

MIT License

Copyright (c) 2026 Sanam Pakuwal

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
