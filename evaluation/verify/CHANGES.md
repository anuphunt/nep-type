# NepType accuracy check

Engine dictionary `77fb2c90cd99`, 101,366 cases in 122 s.

| Set | Mode | Cases | First choice before | First choice now | Top 5 now | Fixed | Broken | Fell out of top 5 |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| nepalipi-words | mixed | 4,092 | 61.3% | 61.3% | 90.0% | 0 | **0** | 0 |
| nepalipi-words | all-nepali | 4,092 | 70.9% | 70.9% | 91.3% | 0 | **0** | 0 |
| english-kept | mixed | 40,196 | 99.9% | 99.9% | 100.0% | 0 | **0** | 0 |
| english-in-nepali | all-nepali | 42,376 | 93.5% | 93.5% | 99.8% | 0 | **0** | 0 |
| realtext | mixed | 2,736 | 97.1% | 97.3% | 99.6% | 3 | **0** | 0 |
| realtext | all-nepali | 2,736 | 96.9% | 97.0% | 99.3% | 3 | **0** | 0 |
| nepalipi-sentences | mixed | 2,569 | 70.1% | 70.1% | 74.9% | 0 | **0** | 0 |
| nepalipi-sentences | all-nepali | 2,569 | 71.4% | 71.4% | 74.9% | 0 | **0** | 0 |

## Fixed (6)

| Set | Typed | First choice now | Expected |
|---|---|---|---|
| realtext|mixed | `sentences-7-retroflex:44#0` | बच्चा | बच्चा |
| realtext|mixed | `sentences-7-retroflex:74#0` | बच्चा | बच्चा |
| realtext|mixed | `sentences-8-future:44#1` | बच्चा | बच्चा |
| realtext|all-nepali | `sentences-7-retroflex:44#0` | बच्चा | बच्चा |
| realtext|all-nepali | `sentences-7-retroflex:74#0` | बच्चा | बच्चा |
| realtext|all-nepali | `sentences-8-future:44#1` | बच्चा | बच्चा |
