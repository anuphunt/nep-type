# NepType accuracy check

Engine dictionary `77fb2c90cd99`, 101,366 cases in 33 s.

| Set | Mode | Cases | First choice before | First choice now | Top 5 now | Fixed | Broken | Fell out of top 5 |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| nepalipi-words | mixed | 4,092 | 61.3% | 61.3% | 90.0% | 0 | **1** | 0 |
| nepalipi-words | all-nepali | 4,092 | 70.9% | 70.9% | 91.3% | 0 | **1** | 0 |
| english-kept | mixed | 40,196 | 99.9% | 99.9% | 100.0% | 0 | **0** | 0 |
| english-in-nepali | all-nepali | 42,376 | 93.5% | 93.5% | 99.8% | 0 | **2** | 0 |
| realtext | mixed | 2,736 | 97.1% | 97.1% | 99.5% | 2 | **0** | 0 |
| realtext | all-nepali | 2,736 | 96.9% | 96.9% | 99.2% | 2 | **0** | 0 |
| nepalipi-sentences | mixed | 2,569 | 69.9% | 70.1% | 74.9% | 3 | **0** | 0 |
| nepalipi-sentences | all-nepali | 2,569 | 71.2% | 71.4% | 74.9% | 3 | **0** | 0 |

## Broken: right first before, not now (4)

| Set | Typed | First choice now | Expected |
|---|---|---|---|
| nepalipi-words|mixed | `kar` | कर | कार |
| nepalipi-words|all-nepali | `kar` | कर | कार |
| english-in-nepali|all-nepali | `masi` | मसी | मासी |
| english-in-nepali|all-nepali | `yam` | यम | याम |

## Fixed (10)

| Set | Typed | First choice now | Expected |
|---|---|---|---|
| realtext|mixed | `sentences-4-patterns:31#3` | कर | कर |
| realtext|mixed | `sentences-5-final:29#3` | मल | मल |
| realtext|all-nepali | `sentences-4-patterns:31#3` | कर | कर |
| realtext|all-nepali | `sentences-5-final:29#3` | मल | मल |
| nepalipi-sentences|mixed | `long-039#2` | एकै | एकै |
| nepalipi-sentences|mixed | `long-051#9` | एकै | एकै |
| nepalipi-sentences|mixed | `long-069#19` | एकै | एकै |
| nepalipi-sentences|all-nepali | `long-039#2` | एकै | एकै |
| nepalipi-sentences|all-nepali | `long-051#9` | एकै | एकै |
| nepalipi-sentences|all-nepali | `long-069#19` | एकै | एकै |
