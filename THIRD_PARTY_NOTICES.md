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

## Unicode CLDR (emoji suggestion words)

Copyright © 2015-2024 Unicode, Inc. Licensed under the
[Unicode License v3](https://www.unicode.org/license.txt) (SPDX `Unicode-3.0`).

The country and animal names in `engine/data/emoji-words.tsv` are adapted from
English and Nepali emoji and territory names in
[CLDR 49](https://github.com/unicode-org/cldr-json/tree/49.0.0) by
`scripts/build-emoji-words.py`. Keep the
[attribution, list of changes and license text](data/sources/CLDR-ATTRIBUTION.txt)
with source and binary redistributions.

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

## OpenSpec (development skills)

The `openspec-*` skills in `.claude/skills/` and the starter configuration in
`openspec/config.yaml` were generated by
[OpenSpec](https://github.com/Fission-AI/OpenSpec) 1.15.0, copyright (c) 2024
OpenSpec Contributors, under the MIT License. The full license text is in
[`.claude/skills/OPENSPEC_LICENSE.txt`](.claude/skills/OPENSPEC_LICENSE.txt).
They are development tools and are not included in the NepType apps or website.

## iOS direct Nepali keyboard layout

The Traditional key positions in `platforms/ios/NepTypeKeyboard/NepaliKeyLayout.swift`
adapt the MIT-licensed [Nepali MPP Traditional](https://keyman.com/en/keyboards/nepali_mpp_traditional)
phone layout as the documented basis. The optional iOS layout uses the Gboard
Nepali (Nepal) visible key positions documented in the upstream review of
[PR #183](https://github.com/anuphunt/nep-type/pull/183#issuecomment-7815826842).
No Gboard software or assets are included.

[MIT license for the layout](platforms/ios/NepTypeKeyboard/NepaliLayouts-LICENSE.txt).
