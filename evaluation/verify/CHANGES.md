# NepType accuracy check

Engine dictionary `77fb2c90cd99`, 1,679,108 cases in 140 s.

| Set | Mode | Cases | First choice before | First choice now | Top 5 now | Fixed | Broken | Fell out of top 5 |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| reviewed | mixed | 61,964 | new | 99.8% | 100.0% | 0 | **0** | 0 |
| reviewed | all-nepali | 61,964 | new | 99.8% | 100.0% | 0 | **0** | 0 |
| variants | mixed | 224,036 | new | 97.1% | 100.0% | 0 | **0** | 0 |
| variants | all-nepali | 224,036 | new | 97.3% | 100.0% | 0 | **0** | 0 |
| typos | mixed | 503,829 | new | 2.5% | 93.8% | 0 | **0** | 0 |
| typos | all-nepali | 503,829 | new | 2.5% | 93.8% | 0 | **0** | 0 |
| nepalipi-words | mixed | 4,092 | 57.8% | 57.8% | 86.6% | 0 | **0** | 0 |
| nepalipi-words | all-nepali | 4,092 | 63.2% | 63.2% | 86.6% | 1 | **0** | 0 |
| english-kept | mixed | 40,196 | 80.3% | 80.3% | 98.0% | 0 | **1** | 0 |
| english-in-nepali | all-nepali | 41,996 | 94.5% | 94.4% | 99.8% | 0 | **1** | 0 |
| realtext | mixed | 1,963 | 93.9% | 93.8% | 98.1% | 0 | **1** | 0 |
| realtext | all-nepali | 1,963 | 91.9% | 92.6% | 96.9% | 15 | **1** | 0 |
| nepalipi-sentences | mixed | 2,574 | 66.2% | 66.2% | 72.9% | 0 | **0** | 0 |
| nepalipi-sentences | all-nepali | 2,574 | 67.2% | 67.3% | 72.9% | 4 | **0** | 0 |

## Broken: right first before, not now (4)

| Set | Typed | First choice now | Expected |
|---|---|---|---|
| english-kept|mixed | `papa` | पापा | papa |
| english-in-nepali|all-nepali | `auntie` | आन्टी | एन्टी |
| realtext|mixed | `mixed-1:22#2` | स्लोव | slow |
| realtext|all-nepali | `mixed-1:22#2` | स्लोव | स्लो |

## Fixed (20)

| Set | Typed | First choice now | Expected |
|---|---|---|---|
| nepalipi-words|all-nepali | `mobile` | मोबाइल | मोबाइल |
| realtext|all-nepali | `mixed-1:13#3` | सरी | सरि/सरी/सोरी |
| realtext|all-nepali | `mixed-1:17#1` | भिडियो | भिडियो |
| realtext|all-nepali | `mixed-1:22#1` | ल्यापटप | ल्यापटप |
| realtext|all-nepali | `mixed-1:23#2` | कल | कल |
| realtext|all-nepali | `mixed-1:25#0` | बर्थडे | बर्थडे |
| realtext|all-nepali | `mixed-1:32#0` | म्यासेज | म्यासेज |
| realtext|all-nepali | `mixed-1:33#0` | पासवर्ड | पासवर्ड |
| realtext|all-nepali | `mixed-1:34#0` | अनलाइन | अनलाइन |
| realtext|all-nepali | `mixed-2:15#2` | पासवर्ड | पासवर्ड |
| realtext|all-nepali | `mixed-2:20#0` | अनलाइन | अनलाइन |
| realtext|all-nepali | `mixed-3:8#1` | मोबाइल | मोबाइल |
| realtext|all-nepali | `mixed-3:9#1` | कलेज | कलेज |
| realtext|all-nepali | `mixed-3:18#1` | भिडियो | भिडियो |
| realtext|all-nepali | `mixed-3:18#2` | कल | कल |
| realtext|all-nepali | `mixed-3:19#2` | होमवर्क | गृहकार्य/होमवर्क |
| nepalipi-sentences|all-nepali | `long-040#10` | ल्यापटप | ल्यापटप |
| nepalipi-sentences|all-nepali | `long-044#1` | अनलाइन | अनलाइन |
| nepalipi-sentences|all-nepali | `long-096#1` | पासवर्ड | पासवर्ड |
| nepalipi-sentences|all-nepali | `long-098#0` | अनलाइन | अनलाइन |
