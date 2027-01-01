# Design

## Context

The website is static HTML from `landing-page/build.mjs`. It bundles only analytics;
other browser modules are copied to `dist/` and also imported by the Node tests. The
contributor has a working TypeScript converter: one character table and an ordered list
of replacement rules, with no dependencies.

Checks on that converter before this spec:

- All 31 of its test pairs pass.
- 109,673 Nepali Wikipedia words were changed to Preeti and back. 626 differed. After the
  nasal sign correction 233 differ. In a sample, those are mostly source words with
  misspelled or badly ordered characters, or errors in the Unicode to Preeti direction,
  which this change does not ship.
- Its table gives the same value as the new table in decision 4 for all 94 keyboard
  characters. Some Alt code characters were missing or wrong.

## Decisions

### 1. One converter module

`preeti.mjs` exports `preetiToUnicode(text)`. `preeti-tool.mjs` connects it to the page.

Alternative: the Rust engine. Rejected for now, because the page would download the large
engine for a small table. If the apps get this feature later, the table moves to the
engine and this module is removed, so that there is one implementation.

### 2. Convert run by run, not the whole text

The current code runs its rules over the full text, so it also reorders Unicode Nepali
that is already there (`किताब` becomes `कतिाब`). The new code splits the text at Devanagari
runs. Table and rules run only on the text between them.

### 3. Corrections to the rules

- Take `ि` out of the rule that moves a nasal sign after a vowel sign. `ि` belongs to the
  next consonant.
- Put an unattached hook back as `m`. Today it disappears.
- Allow at most four half letters in one cluster. The open-ended pattern takes about one
  second on 20,000 half letters in a row. Normal text converts at about 1 MB in 0.2 s, so
  conversion can run on every input event.

### 4. Character table

The table is new. Each value was read from a drawing of the character in the Preeti font
file from the Education Training Center (SHA-256
`1ae9cb725956cc84c08e53b7880eda51258812338525405ae93c054a7c3c6b3b`). It is not taken from
another converter.

Keyboard characters, all 94:

| Keys | Results |
| --- | --- |
| Digits | `!` १ · `@` २ · `#` ३ · `$` ४ · `%` ५ · `^` ६ · `&` ७ · `*` ८ · `(` ९ · `)` ० |
| Digit keys | `0` ण् · `1` ज्ञ · `2` द्द · `3` घ · `4` द्ध · `5` छ · `6` ट · `7` ठ · `8` ड · `9` ढ |
| Lowercase a–m | `a` ब · `b` द · `c` अ · `d` म · `e` भ · `f` ा · `g` न · `h` ज · `i` ष् · `j` व · `k` प · `l` ि · `m` hook |
| Lowercase n–z | `n` ल · `o` य · `p` उ · `q` त्र · `r` च · `s` क · `t` त · `u` ग · `v` ख · `w` ध · `x` ह · `y` थ · `z` श |
| Capitals A–M | `A` ब् · `B` द्य · `C` ऋ · `D` म् · `E` भ् · `F` ँ · `G` न् · `H` ज् · `I` क्ष् · `J` व् · `K` प् · `L` ी · `M` ः |
| Capitals N–Z | `N` ल् · `O` इ · `P` ए · `Q` त्त · `R` च् · `S` क् · `T` त् · `U` ग् · `V` ख् · `W` ध् · `X` ह् · `Y` थ् · `Z` श् |
| Signs and letters | `'` ु · `"` ू · `[` ृ · `]` े · `{` reph · `}` ै · `\` ् · `\|` ्र · `+` ं · `` ` `` ञ · `~` ञ् · `;` स · `:` स् · `/` र · `>` श्र · `?` रु |
| Punctuation | `,` , · `.` । · `-` ( · `_` ) · `=` . · `<` ? |

The reph goes before the syllable that it follows. The hook changes the letter before it:
प to फ, भ to झ, उ to ऊ, त्र to क्र and त्त to क्त.

On Windows, people type the letters that have no key by holding Alt and typing a number.
The font file has 43 visible characters of this kind. The browser itself inserts the
character, so the page needs no key handling, only a complete table:

| Alt code and character | Result |
| --- | --- |
| 0132 `„` | ध्र |
| 0133 `…` | ‘ |
| 0136 `ˆ` | फ् |
| 0137 `‰` | झ् |
| 0139 `‹` | ङ्घ |
| 0145 `‘` | ु |
| 0149 `•` | ड्ड |
| 0150 `–`, 0151 `—` | unchanged |
| 0152 `˜` | ऽ |
| 0155 `›` | द्र |
| 0161 `¡` | ज्ञ् |
| 0162 `¢` | द्घ |
| 0163 `£` | घ् |
| 0165 `¥` | र्‍ (eyelash ra) |
| 0167 `§` | ट्ट |
| 0170 `ª` | ङ |
| 0171 `«` | ्र |
| 0176 `°` | ड्ढ |
| 0177 `±` | + |
| 0180 `´` | झ |
| 0182 `¶` | ठ्ठ |
| 0191 `¿` | रू |
| 0197 `Å` | हृ |
| 0198 `Æ` | ” |
| 0203 `Ë` | ङ्ग |
| 0204 `Ì` | न्न |
| 0205 `Í` | ङ्क |
| 0206 `Î` | ङ्ख |
| 0210 `Ò` | unchanged |
| 0214 `Ö` | = |
| 0216 `Ø` | ्य |
| 0217 `Ù` | ; |
| 0218 `Ú` | ’ |
| 0219 `Û` | ! |
| 0220 `Ü` | % |
| 0221 `Ý` | ट्ठ |
| 0222 `Þ` | . |
| 0223 `ß` | द्म |
| 0229 `å` | द्व |
| 0230 `æ` | “ |
| 0231 `ç` | ॐ |
| 0247 `÷` | / |

Five more characters are not drawn by this font file, but can be in pasted text:

| Alt code and character | Result |
| --- | --- |
| 0140 `Œ` | unchanged |
| 0146 `’` | ु |
| 0147 `“` | ू |
| 0148 `”` | ू |
| 0187 `»` | unchanged |

- Word changes the `ु` key to `‘` or `’` and the `ू` key to `“` or `”`, so these become the
  vowel signs. This includes `‘`, which the font draws as a small curve.
- `Ò` is drawn as three raised dots with no clear meaning, so it is not guessed.
- `»` and `Œ` have no meaning that this font file can confirm, so they are not guessed.

### 5. Page

Add a page kind `preeti` next to the existing `report` kind in `build.mjs`. Reuse the
typing pad's panel styles and its copy behaviour: write to the clipboard, or select the
result if that fails. Keep the `ph-no-capture ph-no-record` classes on the tool. Add one
`WebApplication` entry to the page's structured data, as the homepage has.

The result is read-only. If it could be edited, the next change to the input would
overwrite the visitor's corrections.

### 6. Existing content

Update the FAQ answer and both articles, and add a link to the Preeti paragraph of the
typing guide, all in both languages. Set `modified` on the two articles, because the
advice changes. The guide only gets a link, so it needs no date.

`topic-queue.json` tells article writers that no converter exists. Correct the two
article angles that say so, and leave only Unicode to Preeti in `deferredIntents`.

## Risks

- **A wrong result looks right.** The page tells visitors to check names and numbers, and
  the original stays in the input.
- **Nepali page text.** A Nepali reader must check it before release.
- **Publishing.** Production deploys only through the maintainer's Netlify build hook, so
  the pages go live when the maintainer chooses.
