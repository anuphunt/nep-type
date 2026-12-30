# NepType accuracy check

Engine dictionary `77fb2c90cd99`, 101,366 cases in 40 s.

| Set | Mode | Cases | First choice before | First choice now | Top 5 now | Fixed | Broken | Fell out of top 5 |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| nepalipi-words | mixed | 4,092 | 61.3% | 61.3% | 90.0% | 1 | **0** | 0 |
| nepalipi-words | all-nepali | 4,092 | 70.9% | 70.9% | 91.3% | 1 | **0** | 0 |
| english-kept | mixed | 40,196 | 99.9% | 99.9% | 100.0% | 0 | **0** | 0 |
| english-in-nepali | all-nepali | 42,376 | 93.5% | 93.5% | 99.8% | 2 | **1** | 0 |
| realtext | mixed | 2,736 | 97.1% | 97.1% | 99.5% | 0 | **0** | 0 |
| realtext | all-nepali | 2,736 | 96.9% | 96.9% | 99.2% | 0 | **0** | 0 |
| nepalipi-sentences | mixed | 2,569 | 70.1% | 70.1% | 74.9% | 0 | **0** | 0 |
| nepalipi-sentences | all-nepali | 2,569 | 71.4% | 71.4% | 74.9% | 0 | **0** | 0 |

## Broken: right first before, not now (1)

| Set | Typed | First choice now | Expected |
|---|---|---|---|
| english-in-nepali|all-nepali | `tis` | तीस | टिज |

## Fixed (4)

| Set | Typed | First choice now | Expected |
|---|---|---|---|
| nepalipi-words|mixed | `tis` | तीस | तीस |
| nepalipi-words|all-nepali | `tis` | तीस | तीस |
| english-in-nepali|all-nepali | `goree` | गोरी | गोरी |
| english-in-nepali|all-nepali | `gori` | गोरी | गोरी |
